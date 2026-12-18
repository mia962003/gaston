-- Word reports from the app: "Something wrong with this word?" and words
-- missing from the dictionary ("Oups… I don't know this one.").
CREATE TABLE IF NOT EXISTS reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  kind TEXT NOT NULL,            -- 'feedback' | 'unknown'
  word TEXT NOT NULL,
  reason TEXT,                   -- wrong_translation, missing_meaning, wrong_example, wrong_pronunciation, other
  note TEXT,
  entry_id INTEGER,              -- dictionary entry, when known
  context TEXT,                  -- the sentence the word was read in
  status TEXT NOT NULL DEFAULT 'open'
);
CREATE INDEX IF NOT EXISTS reports_created ON reports(created_at);
