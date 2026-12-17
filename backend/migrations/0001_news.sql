CREATE TABLE IF NOT EXISTS articles (
  id          TEXT PRIMARY KEY,          -- <date>-<file slug>
  date        TEXT NOT NULL,             -- Paris date the article goes live (YYYY-MM-DD)
  position    INTEGER NOT NULL DEFAULT 0,
  title       TEXT NOT NULL,
  standfirst  TEXT NOT NULL DEFAULT '',
  topic       TEXT NOT NULL,
  tone        TEXT NOT NULL DEFAULT 'neutral',
  slot        TEXT NOT NULL DEFAULT 'rotating',
  body        TEXT NOT NULL,
  word_count  INTEGER NOT NULL DEFAULT 0,
  sources     TEXT NOT NULL DEFAULT '[]', -- JSON [{outlet, url}]
  status      TEXT NOT NULL DEFAULT 'draft', -- draft | approved | rejected
  created_at  TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at  TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS articles_date ON articles (date, status);
