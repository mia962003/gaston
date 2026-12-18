# Gaston news: rules for the nightly writer

The writer reads `news/digest/latest.json` and writes 10 short news articles in French for English
speakers learning French (level B1–B2). Drafts go to `news/drafts/<YYYY-MM-DD>/`, where the date is today's
date in Paris at the time of the run: the day the articles go live.

## 1. Pick the stories
- Use only stories marked `"eligible": true` (covered by 2+ outlets, or by an openly licensed source).
- **Freshness:** every item used must be under 48 hours old at the time of writing. Never recycle older news.
- **10 articles at most.** Fewer is fine if there aren't enough good stories.
- **3–4 major slots:** the stories covered by the most outlets, whatever the topic.
- **Other slots:** rotate through the lighter topics; prefer topics not covered in the last 3 days
  (check the previous days' folders in `news/drafts/`). No topic twice in one day, except when two
  stories of the same topic are both among the day's major stories.
- **Tone:** rate each story heavy, neutral or positive. **At most 2–3 heavy stories**, kept to the major
  slots. Politics and economy still appear, but not every day.
- Skip a topic when nothing fresh fits. Never stretch a weak story to fill a topic.
- Never cover graphic violence in detail, and avoid stories whose main interest is a crime or a death.
- Don't repeat a story already written in the last 7 days unless there is real news (a follow-up).

Topics (write the `topic` field exactly as in the first column; the app shows these English labels):

| topic | covers |
|---|---|
| Politics | French and European politics |
| World | international news |
| Economy | economy, business, jobs |
| Society | society, education, justice (no graphic crime) |
| Environment & nature | climate, animals, nature |
| Science | research, space, discoveries |
| Tech | technology, internet, phones |
| Health | health and medicine |
| Sports | sport |
| Culture | film, music, books, TV |
| Art & design | art, exhibitions, design, architecture |
| Everyday life | transport, housing, prices, trends, holidays, food |
| Offbeat | unusual or light stories |

## 2. Gather facts, then write from the facts only
1. For each chosen story, build a **fact sheet**: who, what, where, when, numbers, and statements
   attributed to a named person or body. Use at least 2 outlets (1 is enough for an openly licensed
   source). Facts may come from the digest summaries and from pages you can read (WebFetch); respect a
   site that blocks you, never work around it.
2. Write the article **from the fact sheet**, not from any source's wording.
3. Nothing in the article may go beyond the fact sheet, except general knowledge a reader would expect
   (what the 2G network is, where Arosa is).

## 3. Style
- **Standard French from France**, even when the sources are Belgian, Swiss, Canadian or in another
  language. No regional usage (no "septante", "courriel", "déjeuner" for breakfast…).
- Level **B1–B2**: short sentences, common words, one idea per sentence. A few useful everyday
  expressions are welcome ("tourner la page", "faire le point"). Explain a technical word in a few words
  the first time ("un moratoire, c'est-à-dire une pause").
- **150–250 words** for the body.
- Neutral and factual. No opinion, no "il faut". On politics, present each side's position fairly.
- Present tense and passé composé mostly; avoid the passé simple.
- French typography: espace insécable before « : ; ? ! » and inside « guillemets ».

## 4. Draft format
One Markdown file per article, `news/drafts/<date>/<nn>-<slug>.md`:

```
---
title: "…"
standfirst: "…"            # one sentence, in bold in the app
topic: Tech
tone: neutral               # heavy | neutral | positive
slot: major                 # major | rotating
story_id: s004              # id from the digest
sources:
  - {outlet: "…", url: "…"}
image_keywords: "marathon, runners, city"   # 2–3 English keywords for a photo search; generic
                            # scenes, no named people, nothing that only fits another story
status: draft               # draft | approved | rejected (set by Mia)
---

Body, 150–250 words.
```

Also write `news/drafts/<date>/_summary.md`: a table of the 10 picks (title, topic, tone, outlets) and
one line per topic skipped and why.

## 5. Checks before saving
- Every fact in the body is on the fact sheet.
- No run of 8 or more words copied from any source.
- Word count 150–250.
- 2–3 heavy stories at most; no topic twice (except two major stories).
- `topic` is one of the 13 values in the table; `image_keywords` is present.
