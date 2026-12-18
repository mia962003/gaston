"""Builds Gaston's French→English dictionary as one SQLite file.

Source: the French entries of English Wiktionary, extracted by wiktextract (kaikki.org),
licensed CC BY-SA 4.0. Word frequencies: FrequencyWords (OpenSubtitles 2018, CC BY-SA 4.0).
Run by .github/workflows/dictionary.yml; the result is published as a GitHub release asset
and bundled into the app at build time.

Usage: python dict/build.py <kaikki French jsonl> <frequency list> <out.sqlite>
"""
import json, re, sqlite3, sys, unicodedata
from collections import Counter

SRC, FREQ, OUT = sys.argv[1:4]
POS = {"noun": "noun", "verb": "verb", "adj": "adj", "adv": "adv", "phrase": "expr", "prep_phrase": "expr",
       "idiom": "expr", "proverb": "expr", "intj": "interj", "prep": "prep", "conj": "conj", "pron": "pron",
       "det": "det", "article": "article", "num": "num", "contraction": "contr", "particle": "particle"}
SLANG = {"slang", "vulgar", "argot", "verlan", "derogatory"}
INFORMAL = {"colloquial", "informal", "familiar"}
FORMAL = {"formal", "literary", "dated", "archaic"}
MAX_SENSES = 4


def fold(s):
    s = unicodedata.normalize("NFD", s.lower().replace("’", "'"))
    return "".join(c for c in s if unicodedata.category(c) != "Mn").strip()


FORM_TAGS = {"plural", "feminine", "masculine", "present", "indicative", "imperfect", "future", "conditional",
             "subjunctive", "imperative", "participle", "past", "historic"}


def form_tags(tags):
    """Only the tags the app needs to say "Here in its plural form…"."""
    return " ".join(sorted(t for t in (tags or []) if t in FORM_TAGS))


def register(tags):
    t = set(tags or [])
    if t & SLANG: return "slang"
    if t & INFORMAL: return "informal"
    if t & FORMAL: return "formal"
    return None


def clean_gloss(g):
    g = re.sub(r"\s*\(see (below|above)\)", "", re.sub(r"\s+", " ", g)).strip().rstrip(".")
    return g if 0 < len(g) <= 140 else None


def gender(e):
    tags = set(e.get("tags", []))
    for h in e.get("head_templates", []) or []:
        a = h.get("args", {})
        g = a.get("1") or a.get("g") or ""
        if g.startswith("m") and "f" in g: return "mf"
        if g.startswith("m"): return "m"
        if g.startswith("f"): return "f"
    if "masculine" in tags and "feminine" in tags: return "mf"
    if "masculine" in tags: return "m"
    if "feminine" in tags: return "f"
    return None


def with_article(word, g, pos):
    if pos != "noun" or not g or " " in word.strip() and word.split()[0] in ("le", "la", "les", "l'"):
        return word
    if re.match(r"^[aeiouyhâàéèêëîïôœûù]", word, re.I):
        return "l’" + word
    return ("la " if g == "f" else "le ") + word


freq = {}
for i, line in enumerate(open(FREQ, encoding="utf-8")):
    w = line.split(" ")[0].strip()
    if w and w not in freq: freq[fold(w)] = i + 1

db = sqlite3.connect(OUT)
db.executescript("""
PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF;
CREATE TABLE entries(id INTEGER PRIMARY KEY, word TEXT, display TEXT, fold TEXT, pos TEXT, gender TEXT,
                     feminine TEXT, register TEXT, rank INTEGER, ipa TEXT);
CREATE TABLE senses(entry_id INTEGER, idx INTEGER, gloss TEXT, example TEXT, register TEXT);
CREATE TABLE forms_raw(fold TEXT, entry_id INTEGER, tags TEXT);
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
""")
stats, forms_pending = Counter(), []
eid = 0
for line in open(SRC, encoding="utf-8"):
    e = json.loads(line)
    if e.get("lang_code") not in (None, "fr") or e.get("lang") not in (None, "French"):
        continue
    pos = POS.get(e.get("pos", ""))
    word = (e.get("word") or "").strip()
    if not pos or not word:
        stats["skip_pos"] += 1; continue
    senses, is_form_of = [], []
    for s in e.get("senses", []):
        fo = s.get("form_of") or s.get("alt_of")
        if fo:
            is_form_of.append((fo[0].get("word"), s.get("tags", [])))
            continue
        gl = next((clean_gloss(g) for g in s.get("glosses", []) if clean_gloss(g)), None)
        if not gl or "proper-noun" in s.get("tags", []): continue
        ex = next((x.get("text") for x in s.get("examples", []) if x.get("text") and len(x["text"]) <= 160), None)
        senses.append((gl, ex, register(s.get("tags"))))
    for base, tags in is_form_of:
        if base: forms_pending.append((fold(word), fold(base), pos, form_tags(tags)))
    if not senses:
        stats["form_only"] += 1; continue
    eid += 1
    g = gender(e) if pos == "noun" else None
    fem = next((f["form"] for f in e.get("forms", []) if "feminine" in f.get("tags", []) and f.get("form") != word), None) if pos == "noun" else None
    ipa = next((s["ipa"].strip("/[]") for s in e.get("sounds", []) if s.get("ipa")), None)
    regs = [r for _, _, r in senses[:MAX_SENSES]]
    entry_reg = regs[0] if regs and all(r == regs[0] for r in regs) else None
    display = with_article(word, g, pos)
    if fem: display = f"{word}, {fem}"
    db.execute("INSERT INTO entries VALUES(?,?,?,?,?,?,?,?,?,?)",
               (eid, word, display, fold(word), pos, "mf" if fem else g, fem, entry_reg, freq.get(fold(word)), ipa))
    for i, (gl, ex, r) in enumerate(senses[:MAX_SENSES]):
        db.execute("INSERT INTO senses VALUES(?,?,?,?,?)", (eid, i, gl, ex, r))
    for f in e.get("forms", []):
        fw = (f.get("form") or "").strip()
        if fw and fw != word and " " not in fw and "table-tags" not in f.get("tags", []):
            db.execute("INSERT INTO forms_raw VALUES(?,?,?)", (fold(fw), eid, form_tags(f.get("tags"))))
    stats["entries"] += 1
    stats[f"pos_{pos}"] += 1
    if entry_reg: stats[f"reg_{entry_reg}"] += 1

# inflected forms that have their own page ("mangeait" → "manger")
db.execute("CREATE INDEX entries_fold ON entries(fold)")
for form, base, pos, tags in forms_pending:
    row = db.execute("SELECT id FROM entries WHERE fold=? AND pos=? ORDER BY rank IS NULL, rank LIMIT 1", (base, pos)).fetchone()
    if row: db.execute("INSERT INTO forms_raw VALUES(?,?,?)", (form, row[0], tags)); stats["forms_linked"] += 1
# one row per (form, entry); the primary key doubles as the lookup index
db.executescript("""
CREATE TABLE forms(fold TEXT, entry_id INTEGER, tags TEXT, PRIMARY KEY(fold, entry_id)) WITHOUT ROWID;
INSERT OR IGNORE INTO forms SELECT fold, entry_id, max(tags) FROM forms_raw WHERE fold <> '' GROUP BY fold, entry_id;
DROP TABLE forms_raw;
""")
stats["forms"] = db.execute("SELECT count(*) FROM forms").fetchone()[0]
db.execute("CREATE INDEX senses_entry ON senses(entry_id)")
db.execute("INSERT INTO meta VALUES('source','English Wiktionary via kaikki.org (CC BY-SA 4.0); frequencies: FrequencyWords (CC BY-SA 4.0)')")
db.commit()
db.execute("VACUUM")
db.close()
print(json.dumps(stats, indent=1))
