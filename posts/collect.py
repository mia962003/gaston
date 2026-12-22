#!/usr/bin/env python3
"""Collects French Bluesky posts for Read > Posts. Runs hourly on GitHub (posts.yml).

1. Finds accounts: whoever @gastonapp.bsky.social follows ("seeds"), then who they and
   approved accounts follow.
2. Scores new accounts on their recent posts (French? written by them? casual? political?)
   and approves, rejects, or sends them to the review page (/admin/accounts).
3. Pulls new posts from approved accounts and keeps the ones worth reading.
4. Respects people: drops posts that were deleted, and accounts that opted out of
   being shown off Bluesky (the !no-unauthenticated label) or that block Gaston.

Only Bluesky's public, unauthenticated API is used. Reads and writes go to the D1
database through wrangler, so it needs CLOUDFLARE_API_TOKEN / CLOUDFLARE_ACCOUNT_ID.
"""
import json, os, re, statistics, subprocess, sys, tempfile, time, unicodedata, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone

API = "https://public.api.bsky.app/xrpc/"
GASTON = os.environ.get("GASTON_HANDLE", "gastonapp.bsky.social")
DB = "gaston"
HERE = os.path.dirname(os.path.abspath(__file__))
BACKEND = os.path.join(HERE, "..", "backend")

SCORE_PER_RUN = 40        # new accounts scored per run
INGEST_PER_RUN = 80       # approved accounts refreshed per run
EXPAND_PER_RUN = 10       # accounts whose follows are added as candidates
CHECK_POSTS_PER_RUN = 400 # posts re-checked for deletion per run
MAX_CANDIDATES = 600      # stop expanding when this many wait to be scored

# ---------------------------------------------------------------------------- word lists

CASUAL = set("""mdr ptdr lol jsp jpp tkt wsh wesh frr frérot grave ouf chelou bref genre trop
 kiffer kiffe kif chui chuis jsuis j'suis y'a ya bah ben ouais nan bon zut flemme taf boulot boss
 coloc pote potes daron daronne dodo partiel exam exams fac lycée métro rer bus courses apéro
 relou galère galérer bg meuf mec gars gosse vénère vnr dégoûté stylé pété crevé claqué""".split())
FIRST_PERSON = set("je j' j me m' moi mon ma mes chui jsuis".split())
POLITICS = set("""politique gouvernement ministre ministère président présidente macron élysée
 assemblée sénat député députée élection élections électoral vote voter scrutin législatives
 présidentielle municipales européennes parti lfi rn ps lr renaissance nupes mélenchon bardella
 lepen le-pen zemmour retailleau attal barnier bayrou lecornu réforme loi amendement 49.3 motion
 censure gauche droite extrême-droite extrême-gauche fascisme fasciste facho antifa militant
 manif manifestation grève syndicat trump poutine israël gaza palestine ukraine guerre otan""".split())
TIMELY = set("""ce soir demain hier aujourd'hui aujourdhui cette semaine ce week-end ce weekend
 match finale élection résultats direct live breaking noël réveillon""".split())
STOPWORDS_FR = set("le la les un une des de du et est pas que qui je tu il elle on nous vous ils ça c'est pour dans sur avec mais".split())
STOPWORDS_EN = set("the a an and is are not that who you he she we they it's for in on with but this".split())
SENSITIVE_LABELS = {"porn", "sexual", "nudity", "graphic-media", "gore", "!hide", "!warn"}
BRAND_HINTS = re.compile(r"\b(officiel|official|compte officiel|journal|média|media|rédaction|newsletter|podcast|agence|boutique|shop|store|bot)\b", re.I)


def words(text):
    t = unicodedata.normalize("NFC", text.lower()).replace("’", "'")
    return re.findall(r"[a-zàâäçéèêëîïôöùûüÿœæ0-9'.-]+", t)


def is_french(record, text):
    langs = record.get("langs") or []
    if langs:
        return any(l.lower().startswith("fr") for l in langs)
    w = set(words(text))
    return len(w & STOPWORDS_FR) > len(w & STOPWORDS_EN)


def has_link(record):
    embed = record.get("embed") or {}
    if embed.get("$type", "").startswith("app.bsky.embed.external"):
        return True
    for facet in record.get("facets") or []:
        for f in facet.get("features") or []:
            if f.get("$type") == "app.bsky.richtext.facet#link":
                return True
    return "http://" in record.get("text", "") or "https://" in record.get("text", "")


def political(text):
    w = words(text)
    return sum(1 for x in w if x in POLITICS) >= 1


def timely(text):
    t = " " + " ".join(words(text)) + " "
    return any(f" {x} " in t for x in TIMELY)


# ---------------------------------------------------------------------------- Bluesky

def get(method, retries=3, **params):
    q = urllib.parse.urlencode([(k, v) for k, vs in params.items() for v in (vs if isinstance(vs, list) else [vs]) if v is not None])
    url = API + method + ("?" + q if q else "")
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "GastonApp/1.0 (+https://bsky.app/profile/gastonapp.bsky.social)"})
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (400, 404):
                return None
            if e.code == 429:
                time.sleep(10 * (attempt + 1))
                continue
            time.sleep(2)
        except Exception:
            time.sleep(2)
    return None


def follows(actor, pages=10):
    out, cursor = [], None
    for _ in range(pages):
        r = get("app.bsky.graph.getFollows", actor=actor, limit=100, cursor=cursor)
        if not r:
            break
        out += r.get("follows", [])
        cursor = r.get("cursor")
        if not cursor:
            break
    return out


def blocks_gaston(did, gaston_did):
    """True when the account's public block list contains Gaston."""
    try:
        if did.startswith("did:plc:"):
            with urllib.request.urlopen(f"https://plc.directory/{did}", timeout=20) as r:
                doc = json.load(r)
        else:
            return False
        pds = next(s["serviceEndpoint"] for s in doc.get("service", []) if s.get("id") == "#atproto_pds")
    except Exception:
        return False
    cursor = None
    for _ in range(5):
        q = urllib.parse.urlencode({k: v for k, v in {"repo": did, "collection": "app.bsky.graph.block", "limit": 100, "cursor": cursor}.items() if v})
        try:
            with urllib.request.urlopen(f"{pds}/xrpc/com.atproto.repo.listRecords?{q}", timeout=20) as r:
                page = json.load(r)
        except Exception:
            return False
        if any(rec.get("value", {}).get("subject") == gaston_did for rec in page.get("records", [])):
            return True
        cursor = page.get("cursor")
        if not cursor:
            return False
    return False


def opted_out(author):
    return any(l.get("val") == "!no-unauthenticated" for l in author.get("labels") or [])


# ---------------------------------------------------------------------------- D1

def d1_query(sql):
    out = subprocess.run(["npx", "wrangler", "d1", "execute", DB, "--remote", "--json", "--command", sql],
                         cwd=BACKEND, capture_output=True, text=True)
    if out.returncode != 0:
        sys.exit("D1 query failed: " + out.stderr[-2000:])
    data = json.loads(out.stdout)
    return data[0]["results"] if data else []


def q(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, (int, float)):
        return str(v)
    return "'" + str(v).replace("'", "''") + "'"


class Batch:
    def __init__(self):
        self.sql = []

    def add(self, statement):
        self.sql.append(statement)

    def flush(self):
        if not self.sql:
            return
        for i in range(0, len(self.sql), 400):
            with tempfile.NamedTemporaryFile("w", suffix=".sql", delete=False, encoding="utf-8") as f:
                f.write(";\n".join(self.sql[i:i + 400]) + ";\n")
                path = f.name
            out = subprocess.run(["npx", "wrangler", "d1", "execute", DB, "--remote", "--file", path, "--yes"],
                                 cwd=BACKEND, capture_output=True, text=True)
            os.unlink(path)
            if out.returncode != 0:
                sys.exit("D1 write failed: " + out.stderr[-2000:])
        print(f"  wrote {len(self.sql)} statements")
        self.sql = []


# ---------------------------------------------------------------------------- steps

def upsert_candidate(b, actor, source):
    b.add(f"""INSERT INTO bsky_accounts (did, handle, display_name, avatar, source) VALUES
      ({q(actor['did'])}, {q(actor.get('handle', ''))}, {q(actor.get('displayName') or None)}, {q(actor.get('avatar'))}, {q(source)})
      ON CONFLICT(did) DO UPDATE SET handle = excluded.handle, display_name = excluded.display_name, avatar = excluded.avatar,
      source = CASE WHEN excluded.source = 'seed' THEN 'seed' ELSE bsky_accounts.source END""")


def score_account(acct):
    feed = get("app.bsky.feed.getAuthorFeed", actor=acct["did"], limit=50, filter="posts_with_replies")
    if not feed:
        return "rejected", 0, "Profile not found or private.", [], None
    items = feed.get("feed", [])
    if not items:
        return "rejected", 0, "No posts.", [], None
    author = items[0]["post"]["author"] if items[0]["post"]["author"]["did"] == acct["did"] else None
    if author and opted_out(author):
        return "optout", 0, "Asked not to be shown outside Bluesky.", [], author
    own = [it["post"] for it in items if it["post"]["author"]["did"] == acct["did"] and "reason" not in it]
    reposts = sum(1 for it in items if "reason" in it)
    if len(own) < 5:
        return "rejected", 0, f"Only {len(own)} recent posts of their own.", [], author
    newest = max(p["record"].get("createdAt", "") for p in own)
    if newest < (datetime.now(timezone.utc) - timedelta(days=30)).isoformat():
        return "rejected", 0, "No post in the last 30 days.", [], author

    texts = [p["record"].get("text", "") for p in own]
    fr = sum(1 for p in own if is_french(p["record"], p["record"].get("text", ""))) / len(own)
    median_len = statistics.median(len(t) for t in texts)
    casual = sum(1 for t in texts if set(words(t)) & CASUAL) / len(own)
    first = sum(1 for t in texts if set(words(t)) & FIRST_PERSON) / len(own)
    pol = sum(1 for t in texts if political(t)) / len(own)
    links = sum(1 for p in own if has_link(p["record"])) / len(own)
    repost_ratio = reposts / len(items)
    bio = (author or {}).get("description", "") if author else ""
    brand = bool(BRAND_HINTS.search((acct.get("display_name") or "") + " " + bio))

    score = 0.35 * fr + 0.15 * min(median_len / 80, 1) + 0.2 * casual + 0.15 * first + 0.15 * (1 - links) \
        - 0.6 * pol - 0.15 * repost_ratio - (0.3 if brand else 0)
    notes = f"French {fr:.0%} · casual {casual:.0%} · first person {first:.0%} · political {pol:.0%} · links {links:.0%} · median {median_len:.0f} chars"
    if brand:
        notes += " · looks like a brand or media"
    sample = [t for t in texts if 40 <= len(t) <= 300 and is_french({}, t)][:3]

    if fr < 0.6:
        return "rejected", score, notes + " · mostly not French", sample, author
    if acct["source"] == "seed":
        status = "approved" if (pol < 0.3 and not brand and median_len >= 25) else "review"
    elif score >= 0.62 and pol < 0.15 and not brand:
        status = "approved"
    elif score >= 0.42:
        status = "review"
    else:
        status = "rejected"
    return status, score, notes, sample, author


def keep_post(post):
    rec = post["record"]
    text = rec.get("text", "").strip()
    if rec.get("reply") or rec.get("embed") or has_link(rec):
        return None
    if not (60 <= len(text) <= 300) or not is_french(rec, text):
        return None
    if any(l.get("val") in SENSITIVE_LABELS for l in post.get("labels") or []):
        return None
    if "#" in text and len(re.findall(r"#\w+", text)) > 2:
        return None
    w = set(words(text))
    value = len(w & CASUAL) * 0.3 + min(len(text) / 200, 1)
    return {"text": text, "political": political(text), "evergreen": not timely(text), "score": round(value, 3)}


def main():
    print("Resolving", GASTON)
    me = get("com.atproto.identity.resolveHandle", handle=GASTON)
    if not me:
        sys.exit("Couldn't resolve " + GASTON)
    gaston_did = me["did"]
    b = Batch()

    # 1. seeds and expansion
    seeds = follows(gaston_did)
    print(f"Gaston follows {len(seeds)} accounts")
    for a in seeds:
        upsert_candidate(b, a, "seed")
    b.flush()

    waiting = d1_query("SELECT COUNT(*) AS n FROM bsky_accounts WHERE status = 'candidate'")[0]["n"]
    if waiting < MAX_CANDIDATES:
        roots = d1_query(f"""SELECT did FROM bsky_accounts WHERE status = 'approved'
            ORDER BY (source = 'seed') DESC, COALESCE(optout_checked_at, '') ASC, RANDOM() LIMIT {EXPAND_PER_RUN}""")
        known = {r["did"] for r in d1_query("SELECT did FROM bsky_accounts")}
        added = 0
        for r in roots:
            for a in follows(r["did"], pages=2):
                if a["did"] not in known and a["did"] != gaston_did:
                    upsert_candidate(b, a, "graph")
                    known.add(a["did"])
                    added += 1
        print(f"Added {added} candidates from the graph")
        b.flush()

    # 2. score candidates (seeds first)
    todo = d1_query(f"SELECT did, handle, display_name, source FROM bsky_accounts WHERE status = 'candidate' ORDER BY (source = 'seed') DESC, created_at LIMIT {SCORE_PER_RUN}")
    print(f"Scoring {len(todo)} accounts")
    for acct in todo:
        status, score, notes, sample, author = score_account(acct)
        extra = ""
        if author:
            extra = f", display_name = {q(author.get('displayName') or None)}, avatar = {q(author.get('avatar'))}"
        b.add(f"""UPDATE bsky_accounts SET status = {q(status)}, score = {q(round(score, 3))}, notes = {q(notes)},
            sample = {q(json.dumps(sample, ensure_ascii=False))}, scored_at = datetime('now'){extra} WHERE did = {q(acct['did'])}""")
        print(f"  @{acct['handle']}: {status} ({score:.2f})")
    b.flush()

    # 3. new posts from approved accounts
    approved = d1_query(f"SELECT did, handle FROM bsky_accounts WHERE status = 'approved' ORDER BY COALESCE(ingested_at, '') ASC LIMIT {INGEST_PER_RUN}")
    kept = 0
    for acct in approved:
        feed = get("app.bsky.feed.getAuthorFeed", actor=acct["did"], limit=30, filter="posts_no_replies")
        if feed is None:
            continue
        items = feed.get("feed", [])
        if items and items[0]["post"]["author"]["did"] == acct["did"] and opted_out(items[0]["post"]["author"]):
            b.add(f"UPDATE bsky_accounts SET status = 'optout' WHERE did = {q(acct['did'])}")
            b.add(f"DELETE FROM bsky_posts WHERE did = {q(acct['did'])}")
            continue
        for it in items:
            p = it["post"]
            if "reason" in it or p["author"]["did"] != acct["did"]:
                continue
            k = keep_post(p)
            if not k:
                continue
            kept += 1
            b.add(f"""INSERT INTO bsky_posts (uri, cid, did, text, created_at, reply_count, like_count, political, evergreen, score) VALUES
              ({q(p['uri'])}, {q(p.get('cid'))}, {q(acct['did'])}, {q(k['text'])}, {q(p['record'].get('createdAt'))},
               {q(p.get('replyCount', 0))}, {q(p.get('likeCount', 0))}, {q(k['political'])}, {q(k['evergreen'])}, {q(k['score'])})
              ON CONFLICT(uri) DO UPDATE SET reply_count = excluded.reply_count, like_count = excluded.like_count""")
        b.add(f"UPDATE bsky_accounts SET ingested_at = datetime('now') WHERE did = {q(acct['did'])}")
    print(f"Kept {kept} posts from {len(approved)} accounts")
    b.flush()

    # 4. deleted posts go, and so do accounts that block Gaston
    rows = d1_query(f"SELECT uri FROM bsky_posts ORDER BY COALESCE(checked_at, '') ASC LIMIT {CHECK_POSTS_PER_RUN}")
    gone = 0
    for i in range(0, len(rows), 25):
        uris = [r["uri"] for r in rows[i:i + 25]]
        r = get("app.bsky.feed.getPosts", uris=uris)
        if r is None:
            continue
        alive = {p["uri"]: p for p in r.get("posts", [])}
        for u in uris:
            if u in alive:
                p = alive[u]
                b.add(f"UPDATE bsky_posts SET checked_at = datetime('now'), reply_count = {q(p.get('replyCount', 0))}, like_count = {q(p.get('likeCount', 0))} WHERE uri = {q(u)}")
            else:
                b.add(f"DELETE FROM bsky_posts WHERE uri = {q(u)}")
                gone += 1
    print(f"Removed {gone} deleted posts")
    b.flush()

    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).strftime("%Y-%m-%d %H:%M:%S")
    check = d1_query(f"SELECT did, handle FROM bsky_accounts WHERE status = 'approved' AND COALESCE(optout_checked_at, '') < {q(week_ago)} LIMIT 40")
    for acct in check:
        if blocks_gaston(acct["did"], gaston_did):
            print(f"  @{acct['handle']} blocks Gaston: removed")
            b.add(f"UPDATE bsky_accounts SET status = 'optout' WHERE did = {q(acct['did'])}")
            b.add(f"DELETE FROM bsky_posts WHERE did = {q(acct['did'])}")
        else:
            b.add(f"UPDATE bsky_accounts SET optout_checked_at = datetime('now') WHERE did = {q(acct['did'])}")
    b.flush()
    print("Done")


if __name__ == "__main__":
    main()
