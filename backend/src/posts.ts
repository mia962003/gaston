// Bluesky posts for the app's Read > Posts feed. The collector (posts/collect.py, run hourly
// on GitHub) fills bsky_accounts and bsky_posts; this file only serves them.
//
// GET  /v1/posts/feed?before=<created_at>&limit=30  → newest posts from approved accounts
// POST /v1/posts/report  {uri, did, handle, reason, note}  → "Report this post"

import type { Env } from "./index";

type PostRow = {
  uri: string; cid: string | null; did: string; text: string; created_at: string;
  reply_count: number; like_count: number; political: number; evergreen: number; score: number;
  handle: string; display_name: string | null; avatar: string | null;
};

const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });

export async function handlePosts(request: Request, env: Env, path: string): Promise<Response | null> {
  if (path === "/v1/posts/feed" && request.method === "GET") {
    const url = new URL(request.url);
    const limit = Math.min(Number(url.searchParams.get("limit") ?? 30) || 30, 100);
    const before = url.searchParams.get("before");
    const where = ["a.status = 'approved'", "p.hidden = 0"];
    const args: unknown[] = [];
    if (before) { where.push("p.created_at < ?"); args.push(before); }
    const { results } = await env.DB.prepare(
      `SELECT p.*, a.handle, a.display_name, a.avatar FROM bsky_posts p JOIN bsky_accounts a ON a.did = p.did
       WHERE ${where.join(" AND ")} ORDER BY p.created_at DESC LIMIT ?`,
    ).bind(...args, limit).all<PostRow>();
    return json({
      posts: results.map((r) => ({
        uri: r.uri,
        cid: r.cid,
        text: r.text,
        createdAt: r.created_at,
        replyCount: r.reply_count,
        likeCount: r.like_count,
        political: r.political === 1,
        author: { did: r.did, handle: r.handle, displayName: r.display_name ?? r.handle, avatar: r.avatar },
      })),
    });
  }

  if (path === "/v1/posts/report" && request.method === "POST") {
    let body: Record<string, unknown>;
    try { body = (await request.json()) as Record<string, unknown>; } catch { return json({ error: "invalid json" }, 400); }
    const text = (v: unknown, max: number) => (typeof v === "string" ? v.trim().slice(0, max) : null);
    const uri = text(body.uri, 300);
    const reason = text(body.reason, 20);
    if (!uri || !reason || !["spam", "scam", "harassment", "hate", "sexual", "other"].includes(reason)) {
      return json({ error: "uri and a known reason are required" }, 400);
    }
    await env.DB.prepare("INSERT INTO post_reports (uri, did, handle, reason, note) VALUES (?, ?, ?, ?, ?)")
      .bind(uri, text(body.did, 120), text(body.handle, 120), reason, text(body.note, 1000)).run();
    return json({ ok: true }, 201);
  }
  return null;
}
