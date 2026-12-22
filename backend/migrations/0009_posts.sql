-- Bluesky posts for the Read > Posts feed.
-- Accounts are found from the people @gastonapp.bsky.social follows (and who they follow),
-- scored on their recent posts, then approved automatically or by hand on /admin/accounts.
CREATE TABLE IF NOT EXISTS bsky_accounts (
  did TEXT PRIMARY KEY,
  handle TEXT NOT NULL,
  display_name TEXT,
  avatar TEXT,
  source TEXT NOT NULL DEFAULT 'graph',     -- 'seed' (followed by Gaston) | 'graph'
  status TEXT NOT NULL DEFAULT 'candidate', -- candidate | review | approved | rejected | optout
  score REAL,
  notes TEXT,                               -- why it scored that way (shown on the review page)
  sample TEXT,                              -- JSON: a few recent posts, for review
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  scored_at TEXT,
  ingested_at TEXT,
  optout_checked_at TEXT,
  reviewed_at TEXT
);
CREATE INDEX IF NOT EXISTS bsky_accounts_status ON bsky_accounts(status);

CREATE TABLE IF NOT EXISTS bsky_posts (
  uri TEXT PRIMARY KEY,
  cid TEXT,
  did TEXT NOT NULL,
  text TEXT NOT NULL,
  created_at TEXT NOT NULL,
  reply_count INTEGER NOT NULL DEFAULT 0,
  like_count INTEGER NOT NULL DEFAULT 0,
  political INTEGER NOT NULL DEFAULT 0,
  evergreen INTEGER NOT NULL DEFAULT 1,
  score REAL NOT NULL DEFAULT 0,
  indexed_at TEXT NOT NULL DEFAULT (datetime('now')),
  checked_at TEXT,
  hidden INTEGER NOT NULL DEFAULT 0         -- 1 when taken down after a report
);
CREATE INDEX IF NOT EXISTS bsky_posts_created ON bsky_posts(created_at);
CREATE INDEX IF NOT EXISTS bsky_posts_did ON bsky_posts(did);

-- Reports on posts from the app ("Report this post").
CREATE TABLE IF NOT EXISTS post_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  uri TEXT NOT NULL,
  did TEXT,
  handle TEXT,
  reason TEXT NOT NULL,     -- spam | scam | harassment | hate | sexual | other
  note TEXT,
  status TEXT NOT NULL DEFAULT 'open'
);
