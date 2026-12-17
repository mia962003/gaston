// Gaston content API (Cloudflare Worker + D1).
//
// GET /v1/health                    → { ok: true }
// GET /v1/news?date=YYYY-MM-DD      → approved articles for that Paris date (default: today)
// GET /v1/news/feed?before=YYYY-MM-DD&limit=30
//                                   → approved articles, newest first (the app's News list)
// GET /v1/news/:id                  → one approved article
//
// During development, add ?drafts=1 to include drafts (never rejected articles).
// /admin is the password-protected review page (see admin.ts).

import { handleAdmin } from "./admin";

export interface Env {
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
            url: row.image_url,
            alt: row.image_alt ?? "",
            creditName: row.image_credit_name ?? "",
            creditUrl: row.image_credit_url ?? "",
            sourceUrl: "https://unsplash.com/?utm_source=gaston&utm_medium=referral",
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
      const { results } = await env.DB.prepare(
        `SELECT * FROM articles WHERE ${where.join(" AND ")} ORDER BY date DESC, position ASC LIMIT ?`,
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
