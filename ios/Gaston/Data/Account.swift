import Foundation
import Security
import SwiftData

/// The Gaston account: signs in (Apple or an emailed code) and keeps a backup of words, cards,
/// packs and progress on Gaston's server, so a new phone gets everything back.
@MainActor @Observable
final class Account {
    static let shared = Account()

    private(set) var email: String? = UserDefaults.standard.string(forKey: "account.email")
    private(set) var token: String? = Keychain.read("account.token")
    private(set) var lastBackup: Date? = UserDefaults.standard.object(forKey: "account.lastBackup") as? Date

    var signedIn: Bool {
        if let s = ScreenshotMode.screen { return s.hasSuffix("-signedin") }
        return token != nil
    }
    var shownEmail: String { ScreenshotMode.isActive ? "mia@email.com" : (email ?? "your Apple account") }

    private init() {}

    enum Failure: Error, Equatable { case invalidEmail, wrongCode, expired, tooMany, emailUnavailable, offline, rejected }

    struct Session: Decodable { let token: String; let email: String?; let created: Bool }

    // MARK: Sign in

    func signInWithApple(identityToken: String, context: ModelContext) async throws -> Session {
        let s: Session = try await call("v1/auth/apple", body: ["identityToken": identityToken])
        UserDefaults.standard.set("apple", forKey: "account.method")
        await finishSignIn(s, context: context)
        return s
    }

    func sendCode(to email: String) async throws {
        let _: [String: Bool] = try await call("v1/auth/email/start", body: ["email": email])
    }

    func verify(email: String, code: String, context: ModelContext, restoring: Bool = true) async throws -> Session {
        let s: Session = try await call("v1/auth/email/verify", body: ["email": email, "code": code])
        UserDefaults.standard.set("email", forKey: "account.method")
        await finishSignIn(s, context: context, restoring: restoring)
        return s
    }

    private func finishSignIn(_ s: Session, context: ModelContext, restoring: Bool = true) async {
        token = s.token
        Keychain.write("account.token", s.token)
        email = s.email
        UserDefaults.standard.set(s.email, forKey: "account.email")
        // a new phone gets its words back; then this phone's words go up
        guard restoring else { return }
        await restore(context: context)
        await backUp(context: context)
    }

    func signOut() async {
        if token != nil { let _: [String: Bool]? = try? await call("v1/auth/signout", body: [String: String]()) }
        clear()
    }

    func deleteAccount() async throws {
        let _: [String: Bool] = try await call("v1/account", method: "DELETE")
        clear()
    }

    private func clear() {
        token = nil
        email = nil
        lastBackup = nil
        Keychain.delete("account.token")
        for k in ["account.email", "account.lastBackup"] { UserDefaults.standard.removeObject(forKey: k) }
    }

    // MARK: Backup

    /// Sends this phone's words, packs, progress and settings to the account.
    func backUp(context: ModelContext) async {
        guard token != nil, !ScreenshotMode.isActive else { return }
        let snapshot = Backup(context: context)
        guard let data = try? JSONEncoder.backup.encode(snapshot) else { return }
        var request = request("v1/backup", method: "PUT")
        request.httpBody = data
        guard let (_, r) = try? await URLSession.shared.data(for: request) else { return }
        switch (r as? HTTPURLResponse)?.statusCode {
        case 200:
            lastBackup = .now
            UserDefaults.standard.set(lastBackup, forKey: "account.lastBackup")
        case 401:
            clear()   // the account was deleted or signed out elsewhere
        default:
            break
        }
    }

    /// Adds the account's backup to this phone (words already here are kept).
    @discardableResult
    func restore(context: ModelContext) async -> Int {
        guard token != nil else { return 0 }
        struct Wrapper: Decodable { let data: Backup }
        guard let (data, r) = try? await URLSession.shared.data(for: request("v1/backup")),
              (r as? HTTPURLResponse)?.statusCode == 200,
              let backup = try? JSONDecoder.backup.decode(Wrapper.self, from: data).data else { return 0 }
        return backup.apply(to: context)
    }

    // MARK: Network

    private func request(_ path: String, method: String = "GET") -> URLRequest {
        var r = URLRequest(url: APIClient.live.baseURL.appending(path: path))
        r.httpMethod = method
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return r
    }

    private func call<T: Decodable, B: Encodable>(_ path: String, method: String = "POST", body: B) async throws -> T {
        var r = request(path, method: method)
        r.httpBody = try JSONEncoder().encode(body)
        return try await run(r)
    }

    private func call<T: Decodable>(_ path: String, method: String) async throws -> T {
        try await run(request(path, method: method))
    }

    private func run<T: Decodable>(_ r: URLRequest) async throws -> T {
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: r) } catch { throw Failure.offline }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return try JSONDecoder().decode(T.self, from: data) }
        let code = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
        switch code {
        case "invalid_email": throw Failure.invalidEmail
        case "wrong_code": throw Failure.wrongCode
        case "code_expired": throw Failure.expired
        case "too_many_codes", "too_many_attempts": throw Failure.tooMany
        case "email_unavailable": throw Failure.emailUnavailable
        default: throw Failure.rejected
        }
    }
}

// MARK: - The backup itself

struct Backup: Codable {
    struct Word: Codable {
        var id: UUID, term: String, pos: String?, gender: String?, meanings: [Meaning], progress: String
        var createdAt: Date, dictionaryId: Int?, pack: String?, source: String?
        var due: Date?, stability: Double, difficulty: Double, reps: Int, lapses: Int, cardState: Int, lastReview: Date?
    }
    struct PackRow: Codable { var key: String, name: String, icon: String, color: String, isGaston: Bool, order: Int }
    struct Day: Codable { var date: String, reviewed: Int, newSeen: Int, done: Bool }

    var version = 1
    var words: [Word]
    var packs: [PackRow]
    var days: [Day]
    var settings: [String: String]

    static let settingKeys = ["profileName", "frenchLevel", "mutedWordsList", "newPerDay", "reviewDirection", "reviewMode",
                              "intensive", "tolerateAccents", "tolerateTypos", "autoplayAudio", "hideSlowDown"]

    @MainActor init(context: ModelContext) {
        let ws = (try? context.fetch(FetchDescriptor<SavedWord>())) ?? []
        words = ws.map {
            Word(id: $0.id, term: $0.term, pos: $0.pos, gender: $0.gender, meanings: $0.meanings, progress: $0.progressRaw,
                 createdAt: $0.createdAt, dictionaryId: $0.dictionaryId, pack: $0.pack?.key, source: $0.source,
                 due: $0.due, stability: $0.stability, difficulty: $0.difficulty, reps: $0.reps, lapses: $0.lapses,
                 cardState: $0.cardStateRaw, lastReview: $0.lastReview)
        }
        packs = ((try? context.fetch(FetchDescriptor<Pack>())) ?? []).map {
            PackRow(key: $0.key, name: $0.name, icon: $0.icon, color: $0.color, isGaston: $0.isGaston, order: $0.order)
        }
        days = ((try? context.fetch(FetchDescriptor<DayLog>())) ?? []).map {
            Day(date: $0.date, reviewed: $0.reviewed, newSeen: $0.newSeen, done: $0.done)
        }
        var s: [String: String] = [:]
        for k in Self.settingKeys {
            if let v = UserDefaults.standard.object(forKey: k) { s[k] = "\(v)" }
        }
        settings = s
    }

    /// Adds what this phone doesn't have yet. Returns how many words were added.
    @MainActor func apply(to context: ModelContext) -> Int {
        var packsByKey = Dictionary(((try? context.fetch(FetchDescriptor<Pack>())) ?? []).map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for p in packs where packsByKey[p.key] == nil {
            let pack = Pack(key: p.key, name: p.name, icon: p.icon, color: PackColor(rawValue: p.color) ?? .blue, isGaston: p.isGaston, order: p.order)
            context.insert(pack)
            packsByKey[p.key] = pack
        }
        let existing = (try? context.fetch(FetchDescriptor<SavedWord>())) ?? []
        let ids = Set(existing.map(\.id))
        let terms = Set(existing.map { WordGrammar.fold($0.term) })
        var added = 0
        for w in words where !ids.contains(w.id) && !terms.contains(WordGrammar.fold(w.term)) {
            let word = SavedWord(term: w.term, pos: w.pos, gender: w.gender, meanings: w.meanings,
                                 pack: w.pack.flatMap { packsByKey[$0] }, dictionaryId: w.dictionaryId, createdAt: w.createdAt)
            word.id = w.id
            word.progressRaw = w.progress
            word.source = w.source
            word.due = w.due; word.stability = w.stability; word.difficulty = w.difficulty
            word.reps = w.reps; word.lapses = w.lapses; word.cardStateRaw = w.cardState; word.lastReview = w.lastReview
            context.insert(word)
            added += 1
        }
        let logged = Set(((try? context.fetch(FetchDescriptor<DayLog>())) ?? []).map(\.date))
        for d in days where !logged.contains(d.date) {
            let log = DayLog(date: d.date)
            log.reviewed = d.reviewed; log.newSeen = d.newSeen; log.done = d.done
            context.insert(log)
        }
        for (k, v) in settings where UserDefaults.standard.object(forKey: k) == nil {
            if let i = Int(v) { UserDefaults.standard.set(i, forKey: k) }
            else if v == "1" || v == "0" { UserDefaults.standard.set(v == "1", forKey: k) }
            else { UserDefaults.standard.set(v, forKey: k) }
        }
        try? context.save()
        return added
    }
}

extension JSONEncoder {
    static var backup: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
}
extension JSONDecoder {
    static var backup: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}

/// The session token lives in the Keychain, not in UserDefaults.
enum Keychain {
    static func read(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func write(_ key: String, _ value: String) {
        delete(key)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecValueData as String: Data(value.utf8),
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete(_ key: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key] as CFDictionary)
    }
}
