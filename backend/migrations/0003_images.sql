-- Article photos from Unsplash, picked by Mia on the review page.
ALTER TABLE articles ADD COLUMN image_keywords TEXT NOT NULL DEFAULT '';
ALTER TABLE articles ADD COLUMN image_candidates TEXT;        -- cached Unsplash search results (JSON)
ALTER TABLE articles ADD COLUMN image_candidates_page INTEGER NOT NULL DEFAULT 0;
ALTER TABLE articles ADD COLUMN image_id TEXT;
ALTER TABLE articles ADD COLUMN image_url TEXT;               -- Unsplash URL, hotlinked as required
ALTER TABLE articles ADD COLUMN image_alt TEXT;
ALTER TABLE articles ADD COLUMN image_credit_name TEXT;
ALTER TABLE articles ADD COLUMN image_credit_url TEXT;
ALTER TABLE articles ADD COLUMN image_choice TEXT NOT NULL DEFAULT 'pending'; -- pending | chosen | none
