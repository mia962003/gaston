-- New search words for the Banksy article: forget the old results so they are used.
UPDATE articles SET image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-18-banksy-newport-office-party';
