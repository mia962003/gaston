"""Checks a day's drafts before they are pushed. Usage: python3 news/check.py YYYY-MM-DD [source.txt ...]

Compares every draft with all headlines and summaries in that day's digest, plus any extra text
files given (notes or extracts from source pages). Exits with 1 if a rule in WRITING.md is broken.
"""
import collections, json, pathlib, re, sys

HERE = pathlib.Path(__file__).parent
# The digests live in the private repo mia962003/gaston-news, cloned next to this one.
DIGESTS = pathlib.Path(__import__("os").environ.get("GASTON_NEWS_DIGEST", HERE.parent.parent / "gaston-news" / "digest"))
TOPICS = {"Politics", "World", "Economy", "Society", "Environment & nature", "Science", "Tech", "Health",
          "Sports", "Culture", "Art & design", "Everyday life", "Offbeat"}
FAIL, WARN = 8, 6  # words in a row shared with a source


def words(text):
    return re.findall(r"\w+", text.lower())


def field(head, name):
    m = re.search(rf'^{name}: *"?(.*?)"?(?: +#.*)?$', head, re.M)
    return m[1] if m else ""


def main(date, extra):
    digest = DIGESTS / f"{date}.json"
    if not digest.exists():
        digest = DIGESTS / "latest.json"
    sources = [(i["outlet"], words(i["title"] + " . " + (i["summary"] or "")))
               for s in json.loads(digest.read_text())["stories"] for i in s["items"]]
    sources += [(p, words(pathlib.Path(p).read_text())) for p in extra]
    grams = collections.defaultdict(set)
    for outlet, w in sources:
        for k in range(len(w) - WARN + 1):
            grams[tuple(w[k:k + WARN])].add(outlet)

    bad, topics, heavy = 0, collections.defaultdict(list), 0
    files = sorted((HERE / "drafts" / date).glob("[0-9]*.md"))
    for f in files:
        _, head, body = f.read_text().split("---\n", 2)
        errors, warnings = [], []
        count = len([w for w in body.split() if re.search(r"\w", w)])
        if not 150 <= count <= 250:
            errors.append(f"{count} words")
        topic = field(head, "topic")
        topics[topic].append(field(head, "slot"))
        heavy += field(head, "tone") == "heavy"
        if topic not in TOPICS:
            errors.append(f"unknown topic {topic!r}")
        if not field(head, "image_keywords"):
            errors.append("no image_keywords")
        if len(set(re.findall(r'outlet: "([^"]+)"', head))) < 2:
            warnings.append("only one source (fine only if openly licensed)")
        for part in (field(head, "title"), field(head, "standfirst"), body):
            w, k = words(part), 0
            while k <= len(w) - WARN:
                end, shared = k, set()
                while end <= len(w) - WARN and tuple(w[end:end + WARN]) in grams:
                    shared |= grams[tuple(w[end:end + WARN])]
                    end += 1
                if end > k:
                    run = w[k:end + WARN - 1]
                    (errors if len(run) >= FAIL else warnings).append(
                        f'{len(run)} words in a row: "{" ".join(run)}" ({", ".join(sorted(shared))})')
                k = max(end, k + 1)
        bad += len(errors)
        print(f"{'FAIL' if errors else 'ok  '} {f.name} ({count} words)")
        for e in errors: print("     error:", e)
        for x in warnings: print("     look at:", x)
    if heavy > 3:
        bad += 1; print(f"error: {heavy} heavy stories")
    if len(files) > 10:
        bad += 1; print(f"error: {len(files)} articles")
    for t, slots in topics.items():
        if len(slots) > 1 and not (len(slots) == 2 and set(slots) == {"major"}):
            bad += 1; print(f"error: topic {t} used {len(slots)} times")
    return 1 if bad or not files else 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2:]))
