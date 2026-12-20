# Gaston news: rules for the nightly writer

The writer reads `digest/latest.json` in the private repo `mia962003/gaston-news` (cloned next to this one) and writes 10 short news articles in French for English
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
2. Write the article **from the fact sheet**, not from any source's wording. Facts on the sheet are short
   notes in your own words, never pasted sentences. When the Agent tool is available, give the fact
   sheets and section 3 to one separate agent that writes the articles without seeing any source text.
3. **Never lean on one source.** Don't follow the order of any article; choose your own angle and
   structure. Most of the details must not come from a single outlet: if they do, find another source
   or drop some. Extra context (background, a comparison, an explanation for learners) should be ours.
4. **Credit what belongs to someone.** An expert's opinion or analysis, or a fact only one outlet has,
   is attributed in the text ("selon X…"). Never present someone's interpretation as Gaston's.
5. In `sources`, list only outlets whose facts are really used.
6. Nothing in the article may go beyond the fact sheet, except general knowledge a reader would expect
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
image_keywords: "stormy sea waves"      # what to search on Unsplash, in English (see below)
status: draft               # draft | approved | rejected (set by Mia)
---

Body, 150–250 words.
```

**Photo search words.** The photo must tell the reader what the story is about before they read it. Work
it out in this order, for each article, after the text is written:
1. **What is this article really about?** Finish the sentence "This is a story about…" in a few words:
   the event or the idea, not the places and names in it. "Storm Diane hits the coast as holidays start"
   is about a storm, not about Brittany.
2. **What single scene shows that?** Something a photographer could have taken: "big waves in a storm".
3. **Write it as a search** of 2–4 plain English words: a thing plus its state or action
   ("stormy sea waves", "street protest France"). Not a list of ideas, not an abstract word ("budget",
   "veto"), not a bare country or region.
4. **Check the mood.** Picture the prettiest, most ordinary photo this search could return. If it would
   look wrong next to the title (a sunny beach for a storm, a postcard of Lebanon for departing peacekeepers,
   a lovely street for a shop closing down), the search is wrong: add the state, or change the subject.

More rules:
- A place name alone only when the place itself is the subject (Toulouse becomes the third largest city →
  "Toulouse"). When something happens there, search for what happens.
- A film, series, artwork, product or logo we can't show: go wider, to something true and related that
  can't be mistaken for the real thing. New Harry Potter series → "Glenfinnan viaduct train"; new Banksy
  mural in Newport → "Newport Wales". Never a look-alike ("yellow balloon painted wall").
- No photo of someone else's artwork: the Unsplash licence covers the photo, not the work in it.
- No named people, nothing that only fits another story, and nothing more dramatic than the facts
  (no burning ship or riot unless that is the story).

| Story | Wrong | Right | Why |
|---|---|---|---|
| Storm on the Atlantic coast | Brittany waves | stormy sea waves | the weather is the story |
| UN peacekeepers leave Lebanon | Lebanon | UN peacekeepers | a postcard says nothing about it |
| Big Paris store closes down | Paris rue de Rivoli | store closing sale | the closing is the story |
| Record crowd at a Bordeaux match | Bordeaux | football stadium crowd | the crowd is the story |
| Keeping dogs calm at Christmas | dog Christmas | dog sleeping Christmas | it's about calm, not costumes |

Also write `news/drafts/<date>/_summary.md`: a table of the 10 picks (title, topic, tone, outlets) and
one line per topic skipped and why.

## 5. Checks before saving
- Every fact in the body is on the fact sheet.
- Run `python3 news/check.py <date>` and fix every error. It compares the drafts with all digest texts
  and checks length, topics and tone. Reword the "look at" lines too, unless they are names or figures.
- **Closeness check:** for each article, open again every source page that can be read (French and
  foreign) and compare it with the draft: shared runs of 5+ words, sentences that rephrase or translate
  one source sentence, same order of points. Reword or restructure until only names, figures and set
  phrases match. Never work around a blocked site: say in `_summary.md` which sources could not be checked.
- No run of 8 or more words copied from any source.
- Word count 150–250.
- 2–3 heavy stories at most; no topic twice (except two major stories).
- `topic` is one of the 13 values in the table; `image_keywords` is present.
- Reread the ten titles next to their `image_keywords` only: would a stranger match each photo to its title?
