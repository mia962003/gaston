# News pipeline

1. **Collect** (private repo `mia962003/gaston-news`, GitHub Action `news-digest`, twice nightly):
   `collect.py` reads the feeds, keeps items from the last 48 hours, groups items about the same story
   across outlets and languages, and writes `digest/<date>.json` and `digest/latest.json` there.
   The digests are kept private because they hold press headlines and summaries.
2. **Write** (nightly scheduled Claude task, 22:00 Brasília, with both repos attached): reads
   `gaston-news/digest/latest.json`, picks 10 stories, writes drafts to `drafts/<date>/` in this repo.
3. **Review**: Mia approves drafts before they go live (review page: to be built).

Rules for the writer live in `WRITING.md`; `check.py` runs the automatic checks on a day's drafts.

Only titles, short summaries (≤ 400 characters) and links from the feeds are stored. Full articles are
never stored or republished.
