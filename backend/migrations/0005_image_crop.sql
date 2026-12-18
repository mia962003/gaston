-- Crop chosen on the review page. x/y: 0 = left/top, 1 = right/bottom of the part that
-- doesn't fit in the frame. zoom: 1 = photo just fills the 7:4 frame.
ALTER TABLE articles ADD COLUMN image_crop_x REAL NOT NULL DEFAULT 0.5;
ALTER TABLE articles ADD COLUMN image_crop_y REAL NOT NULL DEFAULT 0.5;
ALTER TABLE articles ADD COLUMN image_crop_zoom REAL NOT NULL DEFAULT 1;

-- Better search words for two articles: forget the old results so the new keywords are used.
UPDATE articles SET image_candidates = NULL, image_candidates_page = 0
 WHERE id IN ('2026-12-18-toulouse-troisieme-ville', '2026-12-18-harry-potter-serie-avant-premiere');
