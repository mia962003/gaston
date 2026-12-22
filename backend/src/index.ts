// Gaston content API (Cloudflare Worker + D1).
//
// GET /v1/health                    → { ok: true }
// POST /v1/reports                  → store a word report from the app (feedback or unknown word)
// GET /v1/news?date=YYYY-MM-DD      → approved articles for that Paris date (default: today)
// GET /v1/news/feed?after=<id>&limit=10
//                                   → approved articles, newest first (the app's News list);
//                                     after: the last article already shown
//                                     (before=YYYY-MM-DD is kept for app builds up to 24)
// GET /v1/news/:id                  → one approved article
// GET /v1/posts/feed, POST /v1/posts/report → Bluesky posts (see posts.ts)
// /v1/auth/*, /v1/backup, /v1/account     → accounts and backup (see accounts.ts)
//
// During development, add ?drafts=1 to include drafts (never rejected articles).
// /admin is the password-protected review page (see admin.ts).

import { handleAdmin } from "./admin";
import { sizedPhoto } from "./unsplash";
import { handlePosts } from "./posts";
import { handleAccounts, type AccountEnv } from "./accounts";

export interface Env extends AccountEnv {
  DB: D1Database;
  ADMIN_PASSWORD?: string;
  UNSPLASH_ACCESS_KEY?: string;
}

type ArticleRow = {
  id: string;
  date: string;
  position: number;
  title: string;
  standfirst: string;
  topic: string;
  tone: string;
  slot: string;
  body: string;
  word_count: number;
  sources: string;
  status: string;
  image_choice?: string;
  image_url?: string | null;
  image_alt?: string | null;
  image_credit_name?: string | null;
  image_credit_url?: string | null;
  image_crop_x?: number;
  image_crop_y?: number;
  image_crop_zoom?: number;
};

const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "access-control-allow-origin": "*",
  "cache-control": "public, max-age=60",
};

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), { status, headers: JSON_HEADERS });
}

function parisToday(): string {
  // en-CA formats dates as YYYY-MM-DD.
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Paris" }).format(new Date());
}

function present(row: ArticleRow) {
  return {
    id: row.id,
    date: row.date,
    position: row.position,
    title: row.title,
    standfirst: row.standfirst,
    topic: row.topic,
    tone: row.tone,
    body: row.body,
    wordCount: row.word_count,
    sources: JSON.parse(row.sources || "[]"),
    status: row.status,
    image:
      row.image_choice === "chosen" && row.image_url
        ? {
            url: sizedPhoto(row.image_url, row.image_crop_zoom ?? 1),
            alt: row.image_alt ?? "",
            creditName: row.image_credit_name ?? "",
            creditUrl: row.image_credit_url ?? "",
            sourceUrl: "https://unsplash.com/?utm_source=gaston&utm_medium=referral",
            crop: { x: row.image_crop_x ?? 0.5, y: row.image_crop_y ?? 0.5, zoom: row.image_crop_zoom ?? 1 },
          }
        : null,
  };
}

function statusFilter(url: URL): string {
  return url.searchParams.get("drafts") === "1" ? "status IN ('approved','draft')" : "status = 'approved'";
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (path === "/admin" || path.startsWith("/admin/")) return handleAdmin(request, env, path);

    if (path === "/v1/reports" && request.method === "POST") return handleReport(request, env);

    if (path.startsWith("/v1/auth/") || path === "/v1/backup" || path === "/v1/account") {
      const res = await handleAccounts(request, env, path);
      if (res) return res;
    }

    if (path.startsWith("/v1/posts/")) {
      const res = await handlePosts(request, env, path);
      if (res) return res;
    }

    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);

    if (path === "/v1/health") return json({ ok: true, today: parisToday() });

    if (path === "/v1/news/feed") {
      const before = url.searchParams.get("before");
      const limit = Math.min(Number(url.searchParams.get("limit") ?? 30) || 30, 100);
      const where = [statusFilter(url), "date <= ?"];
      const args: unknown[] = [parisToday()];
      if (before) {
        where.push("date < ?");
        args.push(before);
      }
      const after = url.searchParams.get("after");
      if (after) {
        // Whatever its status is now: the article may have been unapproved since the app loaded it.
        const last = await env.DB.prepare(`SELECT date, position, id FROM articles WHERE id = ?`).bind(after).first<ArticleRow>();
        if (!last) return json({ error: "unknown article" }, 400);
        where.push("(date < ? OR (date = ? AND (position > ? OR (position = ? AND id > ?))))");
        args.push(last.date, last.date, last.position, last.position, last.id);
      }
      const { results } = await env.DB.prepare(
        `SELECT * FROM articles WHERE ${where.join(" AND ")} ORDER BY date DESC, position ASC, id ASC LIMIT ?`,
      )
        .bind(...args, limit)
        .all<ArticleRow>();
      return json({ articles: results.map(present) });
    }

    if (path === "/v1/news") {
      const date = url.searchParams.get("date") ?? parisToday();
      const { results } = await env.DB.prepare(
        `SELECT * FROM articles WHERE date = ? AND ${statusFilter(url)} ORDER BY position ASC`,
      )
        .bind(date)
        .all<ArticleRow>();
      return json({ date, articles: results.map(present) });
    }

    const one = path.match(/^\/v1\/news\/([\w-]+)$/);
    if (one) {
      const row = await env.DB.prepare(`SELECT * FROM articles WHERE id = ? AND ${statusFilter(url)}`)
        .bind(one[1])
        .first<ArticleRow>();
      return row ? json(present(row)) : json({ error: "not_found" }, 404);
    }

    return json({ error: "not_found" }, 404);
  },
};

const REPORT_KINDS = new Set(["feedback", "unknown"]);
const REPORT_REASONS = new Set(["wrong_translation", "missing_meaning", "wrong_example", "wrong_pronunciation", "other"]);

async function handleReport(request: Request, env: Env): Promise<Response> {
  let body: Record<string, unknown>;
  try {
    body = (await request.json()) as Record<string, unknown>;
  } catch {
    return json({ error: "invalid json" }, 400);
  }
  const text = (v: unknown, max: number) => (typeof v === "string" ? v.trim().slice(0, max) : null);
  const kind = text(body.kind, 20);
  const word = text(body.word, 120);
  const reason = text(body.reason, 40);
  if (!kind || !REPORT_KINDS.has(kind) || !word) return json({ error: "kind and word are required" }, 400);
  if (reason && !REPORT_REASONS.has(reason)) return json({ error: "unknown reason" }, 400);
  const entryId = typeof body.entryId === "number" ? Math.trunc(body.entryId) : null;
  await env.DB.prepare("INSERT INTO reports (kind, word, reason, note, entry_id, context) VALUES (?, ?, ?, ?, ?, ?)")
    .bind(kind, word, reason, text(body.note, 1000), entryId, text(body.context, 500))
    .run();
  return json({ ok: true }, 201);
}
