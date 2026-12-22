import Foundation
import SwiftData

/// Review settings, kept on the device (gaston-gui's Settings).
enum ReviewSettings {
    enum Mode: String, CaseIterable { case flip, type, mix }
    enum Direction: String, CaseIterable { case french, english, mix }

    static var mode: Mode {
        get { Mode(rawValue: UserDefaults.standard.string(forKey: "reviewMode") ?? "") ?? .flip }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "reviewMode") }
    }
    static var direction: Direction {
        get { Direction(rawValue: UserDefaults.standard.string(forKey: "reviewDirection") ?? "") ?? .french }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "reviewDirection") }
    }
    static var tolerateTypos: Bool {
        get { UserDefaults.standard.object(forKey: "tolerateTypos") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "tolerateTypos") }
    }
    /// "ete" counts for "été" when typing French.
    static var tolerateAccents: Bool {
        get { UserDefaults.standard.bool(forKey: "tolerateAccents") }
        set { UserDefaults.standard.set(newValue, forKey: "tolerateAccents") }
    }
    /// French words are read aloud when they show on a card.
    static var autoplayAudio: Bool {
        get { UserDefaults.standard.object(forKey: "autoplayAudio") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoplayAudio") }
    }
    /// New words a day: 5 (relaxed), 10 (steady) or 20 (intense).
    static var newPerDay: Int {
        get { UserDefaults.standard.object(forKey: "newPerDay") as? Int ?? 5 }
        set { UserDefaults.standard.set(newValue, forKey: "newPerDay") }
    }
    static var intensive: Bool {
        get { UserDefaults.standard.bool(forKey: "intensive") }
        set { UserDefaults.standard.set(newValue, forKey: "intensive") }
    }
    static var retention: Double { intensive ? 0.95 : 0.9 }
    /// Like Anki: about 10 reviews for each new word a day, so reviews don't pile up.
    static var reviewLimit: Int { newPerDay * 10 }
    static var hideSlowDown: Bool {
        get { UserDefaults.standard.bool(forKey: "hideSlowDown") }
        set { UserDefaults.standard.set(newValue, forKey: "hideSlowDown") }
    }
}

/// What today's review holds: cards due again, plus new cards up to the daily limit.
struct ReviewQueue: Equatable {
    var reviews = 0, news = 0, newLeft = 0
    var total: Int { reviews + news }

    @MainActor
    static func today(words: [SavedWord], day: DayLog?, now: Date = .now) -> ReviewQueue {
        let due = words.filter { $0.isDue(now) }.count
        let fresh = words.filter(\.isNew).count
        // one daily limit for every card; new words come first so reviews never push them out
        let room = max(0, ReviewSettings.reviewLimit - (day?.reviewed ?? 0))
        let newLeft = max(0, ReviewSettings.newPerDay - (day?.newSeen ?? 0))
        let news = min(fresh, newLeft, room)
        return ReviewQueue(reviews: min(due, room - news), news: news, newLeft: newLeft)
    }
}

@MainActor
enum Review {
    static func day(_ context: ModelContext, create: Bool = false) -> DayLog? {
        let key = DayLog.key()
        if let d = try? context.fetch(FetchDescriptor<DayLog>(predicate: #Predicate { $0.date == key })).first { return d }
        guard create else { return nil }
        let d = DayLog(date: key)
        context.insert(d)
        return d
    }

    /// Takes cards from each pack in turn (verbs, animals, verbs, animals…), keeping each pack's order.
    static func alternatePacks(_ words: [SavedWord]) -> [SavedWord] {
        var groups: [String: [SavedWord]] = [:], order: [String] = []
        for w in words {
            let k = w.pack?.key ?? ""
            if groups[k] == nil { order.append(k) }
            groups[k, default: []].append(w)
        }
        var out: [SavedWord] = [], i = 0
        while out.count < words.count {
            for k in order where i < groups[k]!.count { out.append(groups[k]![i]) }
            i += 1
        }
        return out
    }

    /// Today's cards: due reviews first, then new words up to the limit.
    /// A single pack takes all its words: due, then new, then the rest early.
    static func session(words: [SavedWord], pack: Pack?, day: DayLog?, now: Date = .now) -> [SavedWord] {
        if let pack {
            let pool = words.filter { $0.pack?.key == pack.key }
            let due = pool.filter { $0.isDue(now) }.sorted { ($0.due ?? now) < ($1.due ?? now) }
            let fresh = pool.filter(\.isNew).sorted { $0.createdAt > $1.createdAt }
            let later = pool.filter { !$0.isNew && !$0.isDue(now) }.sorted { ($0.due ?? now) < ($1.due ?? now) }
            return due + fresh + later
        }
        let q = ReviewQueue.today(words: words, day: day, now: now)
        let reviews = alternatePacks(Array(words.filter { $0.isDue(now) }.sorted { ($0.due ?? now) < ($1.due ?? now) }.prefix(q.reviews)))
        // new cards in a random order that stays the same all day
        let seed = DayLog.key(now)
        let fresh = Array(alternatePacks(words.filter(\.isNew).sorted { dayShuffle($0.term, seed) < dayShuffle($1.term, seed) }).prefix(q.news))
        return reviews + fresh
    }

    private static func dayShuffle(_ term: String, _ seed: String) -> UInt64 {
        var h: UInt64 = 1469598103934665603
        for b in (seed + term).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return h
    }

    static func rate(_ word: SavedWord, _ next: CardSchedule, context: ModelContext) {
        let wasNew = word.isNew
        word.schedule = next
        let d = day(context, create: true)!
        d.reviewed += 1
        if wasNew { d.newSeen += 1 }
        try? context.save()
    }

    /// Marks today done when nothing is left. Returns true the first time today.
    static func finishDayIfDone(words: [SavedWord], context: ModelContext) -> Bool {
        guard let d = day(context), !d.done, ReviewQueue.today(words: words, day: d).total == 0 else { return false }
        d.done = true
        try? context.save()
        Reminders.doneToday()
        return true
    }

    /// Days in a row with the review done, ending today (or yesterday, if today isn't done yet).
    static func streak(_ days: [DayLog]) -> Int {
        let done = Set(days.filter(\.done).map(\.date))
        var d = Date.now
        if !done.contains(DayLog.key(d)) { d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while done.contains(DayLog.key(d)) {
            n += 1
            d = Calendar.current.date(byAdding: .day, value: -1, to: d)!
        }
        return n
    }
}

// MARK: - Pack actions (gaston-gui's packActions)

@MainActor
enum PackActions {
    static func words(_ n: Int) -> String { n == 1 ? "1 word" : "\(n) words" }

    /// Adds a Gaston pack. Topic packs become a pack of their own; the essentials fill a starter pack
    /// (`into`, or a new pack when the user wants it separate). Words already saved stay where they are.
    @discardableResult
    static func add(_ gp: GastonPack, into target: Pack? = nil, packs: [Pack], words existing: [SavedWord], context: ModelContext) -> Pack {
        let pack: Pack
        if let target {
            pack = target
        } else if let into = gp.into, let starter = packs.first(where: { $0.key == into }) {
            pack = starter
        } else {
            let key = packs.contains { $0.key == gp.key } ? "\(gp.key)-\(Int(Date.now.timeIntervalSince1970))" : gp.key
            pack = Pack(key: key, name: gp.name, icon: gp.icon, color: gp.packColor, isGaston: !gp.isEssential,
                        order: (packs.map(\.order).max() ?? 0) + 1)
            context.insert(pack)
        }
        let have = Set(existing.map { WordGrammar.fold(WordGrammar.stripArticle($0.term)) })
        let now = Date.now
        for (i, w) in gp.words.enumerated() where !have.contains(WordGrammar.fold(WordGrammar.stripArticle(w.fr))) {
            // keep the list's order: the most useful words come first
            let word = SavedWord(term: w.fr, pos: w.pos, gender: w.gender,
                                 meanings: [Meaning(translation: w.en, example: w.example, register: w.register.flatMap(Register.init(rawValue:)))],
                                 pack: pack, dictionaryId: nil, createdAt: now.addingTimeInterval(-Double(i)))
            word.source = "pack"
            context.insert(word)
        }
        GastonPack.added.insert(gp.key)
        try? context.save()
        return pack
    }

    /// Takes a Gaston pack back out: its words go (with their progress); words the user added stay.
    static func remove(_ gp: GastonPack, packs: [Pack], context: ModelContext) {
        let listed = Set(gp.words.map { WordGrammar.fold(WordGrammar.stripArticle($0.fr)) })
        for p in packs where p.key == gp.key || p.key.hasPrefix(gp.key + "-") || p.key == gp.into {
            for w in p.words where w.source == "pack" && listed.contains(WordGrammar.fold(w.matchKey)) { context.delete(w) }
            if !gp.isEssential { context.delete(p) }
        }
        GastonPack.added.remove(gp.key)
        try? context.save()
    }

    /// Deleting a pack keeps its words in My words, without a pack, unless asked to delete them too.
    static func delete(_ pack: Pack, withWords: Bool, context: ModelContext) {
        for w in pack.words { if withWords { context.delete(w) } else { w.pack = nil } }
        if let gp = GastonPack.all.first(where: { pack.key == $0.key || pack.key == $0.into }) { GastonPack.added.remove(gp.key) }
        context.delete(pack)
        try? context.save()
    }

    static func merge(_ pack: Pack, into other: Pack, name: String, context: ModelContext) {
        for w in pack.words { w.pack = other }
        other.name = name
        context.delete(pack)
        try? context.save()
    }

    static func create(name: String, packs: [Pack], context: ModelContext) -> Pack {
        let look = PackCatalog.newLooks[packs.count % PackCatalog.newLooks.count]
        let pack = Pack(key: "mine-\(UUID().uuidString.prefix(8))", name: name, icon: look.0, color: look.1, isGaston: false,
                        order: (packs.map(\.order).max() ?? 0) + 1)
        context.insert(pack)
        try? context.save()
        return pack
    }

    static func nameTaken(_ name: String, packs: [Pack], except: Pack? = nil) -> Bool {
        let n = WordGrammar.fold(name.trimmingCharacters(in: .whitespaces))
        return packs.contains { $0 !== except && WordGrammar.fold($0.name) == n }
    }
}
