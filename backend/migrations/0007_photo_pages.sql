-- image_candidates_page now counts screens of 6 inside a stored search of up to 30 photos.
-- Older rows hold just the 6 photos of one screen, so they start at the first screen.
UPDATE articles SET image_candidates_page = 1 WHERE image_candidates IS NOT NULL;
