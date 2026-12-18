/// Common French–English false friends: the English look-alike and what that English word is in French.
/// Words spelled the same in both languages are left out on purpose.
enum FauxAmis {
    struct Entry { let looksLike: String; let inFrench: String }

    static func note(for headword: String) -> String? {
        guard let e = list[WordGrammar.fold(headword)] else { return nil }
        return "It looks like “\(e.looksLike)”, but it isn’t. “\(e.looksLike.prefix(1).uppercased() + e.looksLike.dropFirst())” is \(e.inFrench)."
    }

    static let list: [String: Entry] = [
        "actuellement": .init(looksLike: "actually", inFrench: "en fait"),
        "actuel": .init(looksLike: "actual", inFrench: "réel"),
        "eventuellement": .init(looksLike: "eventually", inFrench: "finalement"),
        "librairie": .init(looksLike: "library", inFrench: "bibliothèque"),
        "sensible": .init(looksLike: "sensible", inFrench: "raisonnable"),
        "assister": .init(looksLike: "assist", inFrench: "aider"),
        "attendre": .init(looksLike: "attend", inFrench: "assister à"),
        "rester": .init(looksLike: "rest", inFrench: "se reposer"),
        "location": .init(looksLike: "location", inFrench: "emplacement"),
        "blesser": .init(looksLike: "bless", inFrench: "bénir"),
        "coin": .init(looksLike: "coin", inFrench: "pièce"),
        "monnaie": .init(looksLike: "money", inFrench: "argent"),
        "journee": .init(looksLike: "journey", inFrench: "voyage"),
        "large": .init(looksLike: "large", inFrench: "grand"),
        "lecture": .init(looksLike: "lecture", inFrench: "cours magistral"),
        "preservatif": .init(looksLike: "preservative", inFrench: "conservateur"),
        "excite": .init(looksLike: "excited", inFrench: "impatient"),
        "envie": .init(looksLike: "envy", inFrench: "jalousie"),
        "formidable": .init(looksLike: "formidable", inFrench: "redoutable"),
        "deception": .init(looksLike: "deception", inFrench: "tromperie"),
        "decevoir": .init(looksLike: "deceive", inFrench: "tromper"),
        "pretendre": .init(looksLike: "pretend", inFrench: "faire semblant"),
        "supporter": .init(looksLike: "support", inFrench: "soutenir"),
        "rente": .init(looksLike: "rent", inFrench: "loyer"),
        "raisin": .init(looksLike: "raisin", inFrench: "raisin sec"),
        "chair": .init(looksLike: "chair", inFrench: "chaise"),
        "luxure": .init(looksLike: "luxury", inFrench: "luxe"),
        "car": .init(looksLike: "car", inFrench: "voiture"),
        "cave": .init(looksLike: "cave", inFrench: "grotte"),
        "college": .init(looksLike: "college", inFrench: "université"),
        "phrase": .init(looksLike: "phrase", inFrench: "expression"),
        "propre": .init(looksLike: "proper", inFrench: "convenable"),
        "sympathique": .init(looksLike: "sympathetic", inFrench: "compatissant"),
        "habit": .init(looksLike: "habit", inFrench: "habitude"),
        "ignorer": .init(looksLike: "ignore", inFrench: "ne pas tenir compte de"),
        "issue": .init(looksLike: "issue", inFrench: "problème"),
        "momentanement": .init(looksLike: "momentarily", inFrench: "dans un instant"),
        "achever": .init(looksLike: "achieve", inFrench: "réussir"),
        "agenda": .init(looksLike: "agenda", inFrench: "ordre du jour"),
        "bras": .init(looksLike: "bra", inFrench: "soutien-gorge"),
    ]
}
