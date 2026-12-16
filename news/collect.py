"""Nightly news collector for Gaston.

Reads the RSS/Atom feeds listed in sources.yaml, keeps items from the last
MAX_AGE_HOURS, removes duplicates, groups items about the same story across
outlets and languages, ranks the groups by how many different outlets cover
them, and writes a compact digest for the writer task:

    news/digest/<YYYY-MM-DD>.json   (date = UTC date of the run)
    news/digest/latest.json         (copy of the newest digest)

Only titles, short summaries and links are stored, never full articles.
"""

from __future__ import annotations

import datetime as dt
import html
import json
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import feedparser
import numpy as np
import requests
import yaml

ROOT = Path(__file__).resolve().parent
MAX_AGE_HOURS = 48
SUMMARY_CHARS = 400
GROUP_DISTANCE = 0.32  # cosine distance under which two items count as the same story
MAX_GROUPS = 200
USER_AGENT = "GastonNewsBot/0.1 (+https://github.com/mia962003/gaston; headlines only)"


def clean_text(raw: str | None, limit: int | None = None) -> str:
    text = html.unescape(re.sub(r"<[^>]+>", " ", raw or ""))
    text = re.sub(r"\s+", " ", text).strip()
    if limit and len(text) > limit:
        text = text[:limit].rsplit(" ", 1)[0] + "…"
    return text


def item_time(entry) -> dt.datetime | None:
    for key in ("published_parsed", "updated_parsed", "created_parsed"):
        value = entry.get(key)
        if value:
            return dt.datetime.fromtimestamp(time.mktime(value), tz=dt.timezone.utc)
    return None


def fetch_source(source: dict, now: dt.datetime) -> tuple[dict, list[dict]]:
    health = {"id": source["id"], "name": source["name"], "url": source["url"]}
    try:
        resp = requests.get(source["url"], headers={"User-Agent": USER_AGENT}, timeout=20)
        health["http"] = resp.status_code
        resp.raise_for_status()
        feed = feedparser.parse(resp.content)
    except Exception as exc:  # network errors, 4xx/5xx
        health.update(ok=False, error=str(exc)[:200], items=0, fresh=0)
        return health, []

    items, undated = [], 0
    for entry in feed.entries:
        published = item_time(entry)
        if published is None:
            undated += 1
            continue
        age_h = (now - published).total_seconds() / 3600
        if age_h > MAX_AGE_HOURS or age_h < -2:
            continue
        title = clean_text(entry.get("title"))
        if not title or not entry.get("link"):
            continue
        items.append({
            "source": source["id"],
            "outlet": source["name"],
            "lang": source["lang"],
            "country": source["country"],
            "licence": source["licence"],
            "title": title,
            "summary": clean_text(entry.get("summary") or entry.get("description"), SUMMARY_CHARS),
            "url": entry["link"],
            "published": published.isoformat(timespec="minutes"),
        })
    health.update(ok=True, items=len(feed.entries), fresh=len(items), undated=undated)
    return health, items


def dedupe(items: list[dict]) -> list[dict]:
    seen, out = set(), []
    for item in items:
        key = (item["url"].split("?")[0], item["title"].lower())
        if key[0] in seen or key[1] in seen:
            continue
        seen.update(key)
        out.append(item)
    return out


def embed(texts: list[str]) -> tuple[np.ndarray, float]:
    """Multilingual sentence embeddings, so French and English items about the
    same story land close together. Falls back to TF-IDF if the model is missing."""
    try:
        from sentence_transformers import SentenceTransformer

        model = SentenceTransformer("sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2")
        vectors = model.encode(texts, batch_size=64, normalize_embeddings=True, show_progress_bar=False)
        return vectors, GROUP_DISTANCE
    except Exception as exc:
        print(f"embedding model unavailable ({exc}); falling back to TF-IDF", file=sys.stderr)
        from sklearn.feature_extraction.text import TfidfVectorizer

        vectors = TfidfVectorizer(analyzer="char_wb", ngram_range=(3, 5), min_df=1).fit_transform(texts)
        return vectors.toarray(), 0.75  # character n-grams need a looser threshold


def group(items: list[dict]) -> list[list[int]]:
    if len(items) < 2:
        return [[i] for i in range(len(items))]
    from sklearn.cluster import AgglomerativeClustering

    texts = [f"{it['title']}. {it['summary'][:200]}" for it in items]
    vectors, threshold = embed(texts)
    labels = AgglomerativeClustering(
        n_clusters=None, metric="cosine", linkage="average", distance_threshold=threshold
    ).fit_predict(vectors)
    groups: dict[int, list[int]] = {}
    for idx, label in enumerate(labels):
        groups.setdefault(int(label), []).append(idx)
    return list(groups.values())


def build_digest(now: dt.datetime) -> dict:
    sources = yaml.safe_load((ROOT / "sources.yaml").read_text())["sources"]
    with ThreadPoolExecutor(max_workers=12) as pool:
        results = list(pool.map(lambda s: fetch_source(s, now), sources))
    health = [h for h, _ in results]
    items = dedupe([it for _, batch in results for it in batch])

    stories = []
    for members in group(items):
        story_items = sorted((items[i] for i in members), key=lambda it: it["published"], reverse=True)
        outlets = sorted({it["outlet"] for it in story_items})
        open_licence = any(it["licence"] == "open" for it in story_items)
        stories.append({
            "outlets_count": len(outlets),
            "outlets": outlets,
            "languages": sorted({it["lang"] for it in story_items}),
            "first_seen": min(it["published"] for it in story_items),
            "last_seen": max(it["published"] for it in story_items),
            # Usable if at least 2 outlets cover it, or one openly licensed source.
            "eligible": len(outlets) >= 2 or open_licence,
            "open_licence": open_licence,
            "items": story_items[:8],
        })

    stories.sort(key=lambda s: (s["eligible"], s["outlets_count"], len(s["languages"]), s["last_seen"]), reverse=True)
    stories = stories[:MAX_GROUPS]
    for n, story in enumerate(stories, 1):
        story["id"] = f"s{n:03d}"

    return {
        "generated_at": now.isoformat(timespec="minutes"),
        "max_age_hours": MAX_AGE_HOURS,
        "counts": {
            "sources": len(sources),
            "sources_ok": sum(1 for h in health if h["ok"]),
            "items": len(items),
            "stories": len(stories),
            "eligible_stories": sum(1 for s in stories if s["eligible"]),
        },
        "stories": stories,
        "source_health": health,
    }


def main() -> None:
    now = dt.datetime.now(dt.timezone.utc)
    digest = build_digest(now)
    out_dir = ROOT / "digest"
    out_dir.mkdir(exist_ok=True)
    payload = json.dumps(digest, ensure_ascii=False, indent=1)
    (out_dir / f"{now:%Y-%m-%d}.json").write_text(payload)
    (out_dir / "latest.json").write_text(payload)
    print(json.dumps(digest["counts"]))
    for h in digest["source_health"]:
        if not h["ok"] or h["fresh"] == 0:
            print(f"  check source {h['id']}: {h.get('error') or 'no fresh items'}")


if __name__ == "__main__":
    main()
