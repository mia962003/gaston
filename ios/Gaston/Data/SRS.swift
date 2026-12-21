import Foundation

// Spaced repetition with FSRS (the same algorithm and settings as gaston-gui's ts-fsrs):
// each rating sets when the card comes back. One 10-minute learning step, one 10-minute
// relearning step, 90% target recall (95% when the pace is "intensive").

enum Rating: Int, CaseIterable, Identifiable {
    case again = 1, hard, good, easy
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }
}

enum CardState: Int, Codable { case new = 0, learning, review, relearning }

/// A card's scheduling state, stored on SavedWord.
struct CardSchedule: Equatable {
    var due: Date
    var stability: Double = 0
    var difficulty: Double = 0
    var reps = 0
    var lapses = 0
    var state: CardState = .new
    var lastReview: Date?
}

enum FSRS {
    static let w: [Double] = [0.40255, 1.18385, 3.173, 15.69105, 7.1949, 0.5345, 1.4604, 0.0046, 1.54575, 0.1192,
                              1.01925, 1.9395, 0.11, 0.29605, 2.2698, 0.2315, 2.9898, 0.51655, 0.6621]
    static let decay = -0.5
    static let factor = 19.0 / 81.0
    static let step: TimeInterval = 10 * 60
    static let maxInterval = 36500.0

    static func retrievability(elapsedDays t: Double, stability s: Double) -> Double {
        s <= 0 ? 0 : pow(1 + factor * t / s, decay)
    }

    private static func clampD(_ d: Double) -> Double { min(max(d, 1), 10) }
    private static func initStability(_ g: Rating) -> Double { max(w[g.rawValue - 1], 0.1) }
    private static func initDifficulty(_ g: Rating) -> Double { clampD(w[4] - exp(w[5] * Double(g.rawValue - 1)) + 1) }
    private static func nextDifficulty(_ d: Double, _ g: Rating) -> Double {
        let delta = -w[6] * Double(g.rawValue - 3)
        let damped = d + delta * (10 - d) / 9
        return clampD(w[7] * initDifficulty(.easy) + (1 - w[7]) * damped)
    }
    private static func recallStability(_ d: Double, _ s: Double, _ r: Double, _ g: Rating) -> Double {
        let hard = g == .hard ? w[15] : 1
        let easy = g == .easy ? w[16] : 1
        return s * (exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp(w[10] * (1 - r)) - 1) * hard * easy + 1)
    }
    private static func forgetStability(_ d: Double, _ s: Double, _ r: Double) -> Double {
        let f = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp(w[14] * (1 - r))
        return min(f, s / exp(w[17] * w[18]))
    }
    private static func shortTermStability(_ s: Double, _ g: Rating) -> Double {
        s * exp(w[17] * (Double(g.rawValue) - 3 + w[18]))
    }

    /// Days until the next review for a stability, at the target recall.
    static func interval(_ s: Double, retention: Double) -> Double {
        let i = s / factor * (pow(retention, 1 / decay) - 1)
        return min(max(i.rounded(), 1), maxInterval)
    }

    /// ts-fsrs fuzz: a little randomness so cards added together don't all come back the same day.
    static func fuzz(_ days: Double) -> Double {
        guard days >= 2.5 else { return days }
        var delta = 1.0
        for (start, end, f) in [(2.5, 7.0, 0.15), (7.0, 20.0, 0.1), (20.0, .infinity, 0.05)] {
            delta += f * max(min(days, end) - start, 0)
        }
        let lo = max(2, (days - delta).rounded()), hi = min((days + delta).rounded(), maxInterval)
        return lo >= hi ? lo : Double(Int.random(in: Int(lo)...Int(hi)))
    }

    /// What each rating would do to a card right now.
    static func preview(_ c: CardSchedule, now: Date = .now, retention: Double, fuzzed: Bool = true) -> [Rating: CardSchedule] {
        var out: [Rating: CardSchedule] = [:]
        let elapsed = c.lastReview.map { max(0, now.timeIntervalSince($0) / 86400) } ?? 0
        let r = retrievability(elapsedDays: elapsed, stability: c.stability)
        func days(_ s: Double) -> Double { fuzzed ? fuzz(interval(s, retention: retention)) : interval(s, retention: retention) }

        switch c.state {
        case .new:
            for g in Rating.allCases {
                var n = c
                n.stability = initStability(g); n.difficulty = initDifficulty(g)
                n.reps += 1; n.lastReview = now
                switch g {
                case .again: n.state = .learning; n.due = now + step
                case .hard: n.state = .learning; n.due = now + step * 1.5
                case .good, .easy: n.state = .review; n.due = now + days(n.stability) * 86400
                }
                out[g] = n
            }
            if let good = out[.good], let easy = out[.easy], easy.due <= good.due + 86400 {
                out[.easy]?.due = good.due + 86400
            }
        case .learning, .relearning:
            for g in Rating.allCases {
                var n = c
                n.difficulty = nextDifficulty(c.difficulty, g)
                n.stability = shortTermStability(c.stability, g)
                n.reps += 1; n.lastReview = now
                switch g {
                case .again: n.due = now + step
                case .hard: n.due = now + step * 1.5
                case .good, .easy: n.state = .review; n.due = now + days(n.stability) * 86400
                }
                out[g] = n
            }
            if let good = out[.good], let easy = out[.easy], easy.due <= good.due + 86400 {
                out[.easy]?.due = good.due + 86400
            }
        case .review:
            var ivl: [Rating: Double] = [:]
            for g in Rating.allCases {
                var n = c
                n.difficulty = nextDifficulty(c.difficulty, g)
                n.reps += 1; n.lastReview = now
                if g == .again {
                    n.stability = forgetStability(c.difficulty, c.stability, r)
                    n.lapses += 1; n.state = .relearning; n.due = now + step
                } else {
                    n.stability = recallStability(c.difficulty, c.stability, r, g)
                    ivl[g] = days(n.stability)
                }
                out[g] = n
            }
            // hard ≤ good < easy, as ts-fsrs does
            var hard = ivl[.hard] ?? 1, good = ivl[.good] ?? 1, easy = ivl[.easy] ?? 1
            hard = min(hard, good); good = max(good, hard + 1); easy = max(easy, good + 1)
            out[.hard]?.due = now + hard * 86400
            out[.good]?.due = now + good * 86400
            out[.easy]?.due = now + easy * 86400
        }
        return out
    }

    /// "10 min", "3 h", "8 d", "2 mo", "1 yr"
    static func label(from: Date, to: Date) -> String {
        let min = max(1, Int((to.timeIntervalSince(from) / 60).rounded()))
        if min < 60 { return "\(min) min" }
        let h = Int((Double(min) / 60).rounded())
        if h < 24 { return "\(h) h" }
        let d = Int((Double(h) / 24).rounded())
        if d < 31 { return "\(d) d" }
        let m = Int((Double(d) / 30.4).rounded())
        if m < 12 { return "\(m) mo" }
        return "\(Int((Double(d) / 365).rounded())) yr"
    }
}

// MARK: - Checking a written answer

enum Verdict { case ok, near, bad }

enum AnswerCheck {
    private static func clean(_ s: String) -> String {
        var t = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en"))
        t = t.replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"^\s*(to|the|a|an)\s+"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[^a-z0-9 ]"#, with: " ", options: .regularExpression)
        return t.split(separator: " ").joined(separator: " ")
    }

    /// Every accepted answer: "job, work" → ["job", "work"]; "to miss" also accepts "miss".
    static func answers(_ translation: String) -> [String] {
        translation.components(separatedBy: CharacterSet(charactersIn: ",;/"))
            .flatMap { $0.components(separatedBy: " or ") }
            .map(clean).filter { !$0.isEmpty }
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count), cur = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            cur[0] = i
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            swap(&prev, &cur)
        }
        return prev[b.count]
    }

    /// English answer: exact (accents and "to" don't matter), a typo or two if typos are tolerated, or wrong.
    /// `more`: other meanings from the dictionary also count as right.
    static func checkEnglish(_ typed: String, translation: String, more: [String], tolerateTypos: Bool) -> (Verdict, String) {
        let t = clean(typed)
        guard !t.isEmpty else { return (.bad, "") }
        if let hit = more.flatMap(answers).first(where: { $0 == t }) { return (.ok, hit) }
        let opts = answers(translation)
        guard !opts.isEmpty else { return (.bad, "") }
        let best = opts.map { ($0, distance(t, $0)) }.min { $0.1 < $1.1 }!
        if best.1 == 0 { return (.ok, best.0) }
        if tolerateTypos && best.1 <= (best.0.count <= 4 ? 1 : 2) { return (.near, best.0) }
        return (.bad, best.0)
    }

    /// French answer (English first): "boulangerie" is accepted for "la boulangerie", "réveiller" for "se réveiller".
    static func checkFrench(_ typed: String, word: String, tolerateTypos: Bool, tolerateAccents: Bool = false) -> (Verdict, String) {
        func f(_ x: String) -> String {
            x.lowercased().replacingOccurrences(of: "’", with: "'").split(separator: " ").joined(separator: " ")
        }
        let strip = #"^(le |la |les |l'|un |une |des |se |s')"#
        let full = f(word)
        let bare = full.replacingOccurrences(of: strip, with: "", options: .regularExpression)
        let t = f(typed).replacingOccurrences(of: strip, with: "", options: .regularExpression)
        guard !t.isEmpty else { return (.bad, "") }
        if t == bare { return (.ok, full) }
        let fold = { (x: String) in x.folding(options: .diacriticInsensitive, locale: .init(identifier: "fr")) }
        if tolerateAccents && fold(t) == fold(bare) { return (.ok, full) }
        let d = distance(fold(t), fold(bare)) + (fold(t) == fold(bare) ? 1 : 0) // a missing accent is a small mistake
        if tolerateTypos && d <= (bare.count <= 4 ? 1 : 2) { return (.near, full) }
        return (.bad, full)
    }
}

// MARK: - Blanking the word out of an example (English-first cards)

enum Blank {
    enum Part: Equatable { case text(String), blank }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "fr")).replacingOccurrences(of: "’", with: "'")
    }
    private static let little: Set<String> = ["le", "la", "les", "l", "un", "une", "des", "se", "s", "me", "m", "te", "t", "de", "d", "du", "a", "au", "aux", "en", "y"]
    private static let irregular: [String: [String]] = [
        "etre": ["suis", "es", "est", "sommes", "etes", "sont", "ete", "etais", "etait", "etions", "etiez", "etaient", "serai", "sera", "serons", "seront", "serais", "serait", "sois", "soit", "soyons", "soient"],
        "avoir": ["ai", "as", "a", "avons", "avez", "ont", "eu", "avais", "avait", "avions", "aviez", "avaient", "aurai", "aura", "aurons", "auront", "aurais", "aurait", "aie", "ait"],
        "aller": ["vais", "vas", "va", "allons", "allez", "vont", "alle", "allee", "alles", "allais", "allait", "irai", "ira", "irons", "iront", "irais", "irait", "aille"],
        "faire": ["fais", "fait", "faisons", "faites", "font", "faisais", "faisait", "ferai", "fera", "ferons", "feront", "ferais", "ferait", "fasse"],
        "dire": ["dis", "dit", "disons", "dites", "disent", "disais", "disait", "dirai", "dira"],
        "voir": ["vois", "voit", "voyons", "voyez", "voient", "vu", "vue", "voyais", "voyait", "verrai", "verra"],
        "pouvoir": ["peux", "peut", "pouvons", "pouvez", "peuvent", "pu", "pouvais", "pouvait", "pourrai", "pourra", "pourrais", "pourrait", "puisse"],
        "vouloir": ["veux", "veut", "voulons", "voulez", "veulent", "voulu", "voulais", "voulait", "voudrais", "voudrait", "voudrai", "veuille"],
        "venir": ["viens", "vient", "venons", "venez", "viennent", "venu", "venue", "venais", "venait", "viendrai", "viendra", "vienne"],
        "prendre": ["prends", "prend", "prenons", "prenez", "prennent", "pris", "prise", "prenais", "prenait", "prendrai", "prendra"],
        "mettre": ["mets", "met", "mettons", "mettez", "mettent", "mis", "mise", "mettais", "mettait"],
        "savoir": ["sais", "sait", "savons", "savez", "savent", "su", "savais", "savait", "saurai", "saura", "sache"],
        "devoir": ["dois", "doit", "devons", "devez", "doivent", "du", "devais", "devait", "devrai", "devra", "devrais", "devrait"],
        "falloir": ["faut", "fallu", "fallait", "faudra", "faudrait", "faille"],
        "boire": ["bois", "boit", "buvons", "buvez", "boivent", "bu"],
        "ecrire": ["ecris", "ecrit", "ecrivons", "ecrivez", "ecrivent"],
        "lire": ["lis", "lit", "lisons", "lisez", "lisent", "lu"],
        "vivre": ["vis", "vit", "vivons", "vivez", "vivent", "vecu"],
        "connaitre": ["connais", "connait", "connaissons", "connaissez", "connaissent", "connu"],
        "courir": ["cours", "court", "courons", "courez", "courent", "couru"],
        "ouvrir": ["ouvre", "ouvres", "ouvrons", "ouvrez", "ouvrent", "ouvert", "ouverte"],
        "dormir": ["dors", "dort", "dormons", "dormez", "dorment", "dormi"],
        "sortir": ["sors", "sort", "sortons", "sortez", "sortent", "sorti", "sortie"],
        "partir": ["pars", "part", "partons", "partez", "partent", "parti", "partie"],
        "sentir": ["sens", "sent", "sentons", "sentez", "sentent", "senti"],
        "tenir": ["tiens", "tient", "tenons", "tenez", "tiennent", "tenu"],
        "croire": ["crois", "croit", "croyons", "croyez", "croient", "cru"],
    ]

    static func matches(_ tok: String, _ word: String) -> Bool {
        let t = fold(tok), w = fold(word)
        if t == w || [w + "s", w + "e", w + "es", w + "x", w + "aux"].contains(t) { return true }
        if irregular[w]?.contains(t) == true { return true }
        for end in ["er", "ir", "re", "oir"] where w.hasSuffix(end) && w.count > 4 {
            let stem = String(w.dropLast(end.count))
            if stem.count >= 3 && t.hasPrefix(stem) && t.count <= stem.count + 6 { return true }
        }
        if w.count > 4 && t.count >= w.count - 2 && t.hasPrefix(String(w.dropLast(2))) { return true }
        return false
    }

    /// The sentence with the card's word replaced by a blank, or nil when it can't be found.
    static func out(_ sentence: String, word: String) -> [Part]? {
        let words = fold(word).replacingOccurrences(of: "(", with: " ").replacingOccurrences(of: ")", with: " ")
            .split(whereSeparator: { $0 == " " || $0 == "'" }).map(String.init).filter { !$0.isEmpty && !little.contains($0) }
        guard !words.isEmpty else { return nil }
        // words and the rest, keeping elided bits apart
        var tokens: [String] = []
        var cur = "", curIsWord = false
        for ch in sentence {
            let isW = ch.isLetter || ch == "-"
            if cur.isEmpty { cur = String(ch); curIsWord = isW; continue }
            if isW == curIsWord { cur.append(ch) } else { tokens.append(cur); cur = String(ch); curIsWord = isW }
        }
        if !cur.isEmpty { tokens.append(cur) }
        var parts: [Part] = []
        var hit = false
        for tok in tokens {
            if tok.first?.isLetter == true, words.contains(where: { matches(tok, $0) }) {
                hit = true
                // "fait mine" → one blank
                if case .text(let last)? = parts.last, last.trimmingCharacters(in: .whitespaces).isEmpty,
                   parts.count >= 2, parts[parts.count - 2] == .blank {
                    parts.removeLast(); continue
                }
                parts.append(.blank)
            } else {
                parts.append(.text(tok))
            }
        }
        guard hit else { return nil }
        // an expression ("avoir la flemme"): one blank across the little words in between
        var merged: [Part] = []
        for p in parts {
            if p == .blank, !merged.isEmpty {
                var j = merged.count - 1
                while j >= 0, case .text(let s) = merged[j],
                      s.trimmingCharacters(in: .whitespaces).isEmpty || little.contains(fold(s)) { j -= 1 }
                if j >= 0, merged[j] == .blank, j < merged.count - 1 { merged.removeSubrange((j + 1)...); continue }
            }
            merged.append(p)
        }
        return merged
    }
}
