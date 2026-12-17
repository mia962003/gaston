// Turns news/drafts/<date>/<nn>-<slug>.md into SQL upserts for the articles table.
// Usage: node scripts/drafts-to-sql.mjs <drafts dir> <out.sql>
//
// Content fields always follow the file. The status only changes when the file says
// approved or rejected, so an approval made later in the review page is never undone
// by a re-sync of a file that still says "draft". Text edited in the review page is kept too.

import fs from "node:fs";
import path from "node:path";
import { parse } from "yaml";

const [draftsDir = "../news/drafts", outFile = "drafts.sql"] = process.argv.slice(2);
const q = (v) => (v === null || v === undefined ? "NULL" : `'${String(v).replaceAll("'", "''")}'`);

const statements = [];
let count = 0;
if (fs.existsSync(draftsDir)) {
  for (const date of fs.readdirSync(draftsDir).sort()) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) continue;
    const dir = path.join(draftsDir, date);
    for (const file of fs.readdirSync(dir).sort()) {
      const m = file.match(/^(\d+)-(.+)\.md$/);
      if (!m) continue; // skips _summary.md
      const raw = fs.readFileSync(path.join(dir, file), "utf8");
      const fm = raw.match(/^---\n([\s\S]*?)\n---\n?([\s\S]*)$/);
      if (!fm) {
        console.warn(`skipped (no front matter): ${date}/${file}`);
        continue;
      }
      const meta = parse(fm[1]) ?? {};
      const body = fm[2].trim();
      const words = body.split(/\s+/).filter(Boolean).length;
      const status = ["approved", "rejected"].includes(meta.status) ? meta.status : "draft";
      const id = `${date}-${m[2]}`;
      statements.push(
        `INSERT INTO articles (id, date, position, title, standfirst, topic, tone, slot, body, word_count, sources, status, image_keywords)
VALUES (${q(id)}, ${q(date)}, ${Number(m[1])}, ${q(meta.title)}, ${q(meta.standfirst ?? "")}, ${q(meta.topic)}, ${q(meta.tone ?? "neutral")}, ${q(meta.slot ?? "rotating")}, ${q(body)}, ${words}, ${q(JSON.stringify(meta.sources ?? []))}, ${q(status)}, ${q(meta.image_keywords ?? "")})
ON CONFLICT(id) DO UPDATE SET
  position = excluded.position,
  title = CASE WHEN articles.edited = 1 THEN articles.title ELSE excluded.title END,
  standfirst = CASE WHEN articles.edited = 1 THEN articles.standfirst ELSE excluded.standfirst END,
  body = CASE WHEN articles.edited = 1 THEN articles.body ELSE excluded.body END,
  word_count = CASE WHEN articles.edited = 1 THEN articles.word_count ELSE excluded.word_count END,
  topic = excluded.topic, tone = excluded.tone, slot = excluded.slot, sources = excluded.sources,
  image_keywords = CASE WHEN articles.image_candidates IS NOT NULL THEN articles.image_keywords ELSE excluded.image_keywords END,
  status = CASE WHEN excluded.status = 'draft' THEN articles.status ELSE excluded.status END,
  updated_at = datetime('now');`,
      );
      count++;
    }
  }
}
fs.writeFileSync(outFile, statements.join("\n") + "\n");
console.log(`${count} articles → ${outFile}`);
