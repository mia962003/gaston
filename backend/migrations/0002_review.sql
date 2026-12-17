-- Review page: edits made there are kept even if the draft file is synced again.
ALTER TABLE articles ADD COLUMN edited INTEGER NOT NULL DEFAULT 0;
ALTER TABLE articles ADD COLUMN reviewed_at TEXT;
