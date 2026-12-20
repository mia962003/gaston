-- Photo searches that show what the story is about, not just where it happens (rules in news/WRITING.md).
-- Only articles with no photo picked yet, and whose search words Mia hasn't changed.
UPDATE articles SET image_keywords = 'store closing sale', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-19-bhv-fermeture' AND image_choice = 'pending' AND image_keywords = 'Paris rue de Rivoli';
UPDATE articles SET image_keywords = 'UN peacekeepers', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-19-liban-casques-bleus-depart' AND image_choice = 'pending' AND image_keywords = 'Lebanon';
UPDATE articles SET image_keywords = 'stormy sea waves', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-19-depression-diane' AND image_choice = 'pending' AND image_keywords = 'Brittany waves';
UPDATE articles SET image_keywords = 'dog sleeping Christmas', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-19-chiens-noel-stress' AND image_choice = 'pending' AND image_keywords = 'dog Christmas';
UPDATE articles SET image_keywords = 'street protest France', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-20-mobilisation-19-decembre' AND image_choice = 'pending' AND image_keywords = 'Paris police street';
UPDATE articles SET image_keywords = 'cargo ship at sea', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-20-mer-noire-navires-roumanie' AND image_choice = 'pending' AND image_keywords = 'Black Sea ship';
UPDATE articles SET image_keywords = 'empty cinema seats', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-20-dune-3-chine' AND image_choice = 'pending' AND image_keywords = 'Beijing cinema';
UPDATE articles SET image_keywords = 'Ukraine European Union flags', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-20-hongrie-veto-ukraine-moldavie' AND image_choice = 'pending' AND image_keywords = 'European Union flags Brussels';
UPDATE articles SET image_keywords = 'football stadium crowd', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-20-bordeaux-record-affluence' AND image_choice = 'pending' AND image_keywords = 'Bordeaux';
UPDATE articles SET image_keywords = 'worried looking at phone', image_candidates = NULL, image_candidates_page = 0
 WHERE id = '2026-12-20-fausses-primes-noel' AND image_choice = 'pending' AND image_keywords = 'person reading text message';
