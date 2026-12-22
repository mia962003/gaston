// /admin/accounts: approve or reject Bluesky accounts the collector wasn't sure about,
// and deal with posts reported from the app.

import type { Env } from "./index";
import { page, esc } from "./admin";

type Account = {
  did: string; handle: string; display_name: string | null; avatar: string | null; source: string;
  status: string; score: number | null; notes: string | null; sample: string | null;
};
type Report = { id: number; created_at: string; uri: string; handle: string | null; reason: string; note: string | null; text: string | null };

const back = (to = "/admin/accounts") => new Response(null, { status: 303, headers: { location: to } });

export async function handleAccountsAdmin(request: Request, env: Env, path: string): Promise<Response | null> {
  if (path === "/admin/accounts" && request.method === "GET") return accountsPage(env, new URL(request.url).searchParams);

  const status = path.match(/^\/admin\/accounts\/(did:[\w:.%-]+)\/status$/);
  if (status && request.method === "POST") {
    const did = decodeURIComponent(status[1]);
    const value = String((await request.formData()).get("status"));
    if (!["approved", "rejected", "review"].includes(value)) return new Response("bad status", { status: 400 });
    await env.DB.prepare(`UPDATE bsky_accounts SET status = ?, reviewed_at = datetime('now') WHERE did = ?`).bind(value, did).run();
    if (value === "rejected") await env.DB.prepare(`DELETE FROM bsky_posts WHERE did = ?`).bind(did).run();
    return back(request.headers.get("referer") ?? "/admin/accounts");
  }

  const report = path.match(/^\/admin\/post-reports\/(\d+)$/);
  if (report && request.method === "POST") {
    const action = String((await request.formData()).get("action"));
    const row = await env.DB.prepare(`SELECT * FROM post_reports WHERE id = ?`).bind(Number(report[1])).first<{ uri: string; did: string | null }>();
    if (!row) return back();
    if (action === "hide") await env.DB.prepare(`UPDATE bsky_posts SET hidden = 1 WHERE uri = ?`).bind(row.uri).run();
    if (action === "remove-account" && row.did) {
      await env.DB.prepare(`UPDATE bsky_accounts SET status = 'rejected', reviewed_at = datetime('now'), notes = COALESCE(notes, '') || ' · removed after a report' WHERE did = ?`).bind(row.did).run();
      await env.DB.prepare(`DELETE FROM bsky_posts WHERE did = ?`).bind(row.did).run();
    }
    await env.DB.prepare(`UPDATE post_reports SET status = ? WHERE id = ?`).bind(action === "dismiss" ? "dismissed" : "done", Number(report[1])).run();
    return back();
  }
  return null;
}

async function accountsPage(env: Env, params: URLSearchParams): Promise<Response> {
  const view = ["review", "approved", "rejected"].includes(params.get("view") ?? "") ? params.get("view")! : "review";
  const counts = await env.DB.prepare(`SELECT status, COUNT(*) AS n FROM bsky_accounts GROUP BY status`).all<{ status: string; n: number }>();
  const n = (s: string) => counts.results.find((c) => c.status === s)?.n ?? 0;
  const posts = await env.DB.prepare(`SELECT COUNT(*) AS n FROM bsky_posts WHERE hidden = 0`).first<{ n: number }>();

  const { results: reports } = await env.DB.prepare(
    `SELECT r.*, p.text FROM post_reports r LEFT JOIN bsky_posts p ON p.uri = r.uri WHERE r.status = 'open' ORDER BY r.created_at DESC LIMIT 50`,
  ).all<Report>();
  const { results: accounts } = await env.DB.prepare(
    `SELECT * FROM bsky_accounts WHERE status = ? ORDER BY ${view === "review" ? "score DESC" : "reviewed_at DESC, handle"} LIMIT 100`,
  ).bind(view).all<Account>();

  const tab = (v: string, label: string) =>
    `<a class="tab${v === view ? " on" : ""}" href="/admin/accounts?view=${v}">${label} (${n(v)})</a>`;

  let html = `<p><a href="/admin">← News review</a></p>
    <h1>Bluesky accounts</h1>
    <p class="sub">${n("approved")} approved accounts · ${posts?.n ?? 0} posts in the feed · ${n("candidate")} still to score</p>`;

  if (reports.length) {
    html += `<h2>Reported posts (${reports.length})</h2>`;
    for (const r of reports) {
      html += `<div class="card">
        <p class="meta">@${esc(r.handle ?? "?")} · ${esc(r.reason)} · ${esc(r.created_at)}</p>
        ${r.text ? `<p>${esc(r.text)}</p>` : `<p class="meta">(post no longer in the feed)</p>`}
        ${r.note ? `<p class="meta">Note: ${esc(r.note)}</p>` : ""}
        <form method="post" action="/admin/post-reports/${r.id}" class="row">
          <button name="action" value="hide">Hide this post</button>
          <button name="action" value="remove-account">Remove the account</button>
          <button name="action" value="dismiss" class="ghost">Dismiss</button>
        </form></div>`;
    }
  }

  html += `<nav class="tabs">${tab("review", "To review")}${tab("approved", "Approved")}${tab("rejected", "Rejected")}</nav>`;
  if (!accounts.length) html += `<p class="meta">Nothing here.</p>`;
  for (const a of accounts) {
    const sample: string[] = a.sample ? JSON.parse(a.sample) : [];
    const did = encodeURIComponent(a.did);
    html += `<div class="card">
      <div class="who">${a.avatar ? `<img src="${esc(a.avatar)}" alt="">` : ""}
        <div><b>${esc(a.display_name ?? a.handle)}</b><br>
        <a href="https://bsky.app/profile/${esc(a.handle)}" target="_blank">@${esc(a.handle)}</a>
        · score ${a.score?.toFixed(2) ?? "–"}${a.source === "seed" ? " · followed by Gaston" : ""}</div></div>
      ${a.notes ? `<p class="meta">${esc(a.notes)}</p>` : ""}
      ${sample.map((t) => `<blockquote>${esc(t)}</blockquote>`).join("")}
      <form method="post" action="/admin/accounts/${did}/status" class="row">
        ${a.status !== "approved" ? `<button name="status" value="approved">Approve</button>` : ""}
        ${a.status !== "rejected" ? `<button name="status" value="rejected" class="ghost">Reject</button>` : ""}
      </form></div>`;
  }

  html += `<style>
    .tabs { display:flex; gap:8px; margin:24px 0 12px; } .tab { padding:6px 12px; border-radius:999px; background:#fff; text-decoration:none; color:var(--muted); }
    .tab.on { background:var(--selected); color:var(--link); font-weight:600; }
    .card { background:#fff; border-radius:16px; padding:16px; margin:12px 0; }
    .who { display:flex; gap:12px; align-items:center; } .who img { width:40px; height:40px; border-radius:50%; }
    .meta { color:var(--faint); font-size:14px; margin:6px 0; }
    blockquote { margin:8px 0; padding:8px 12px; background:var(--bg); border-radius:10px; }
    .row { display:flex; gap:8px; margin-top:12px; flex-wrap:wrap; }
    button { font:inherit; font-weight:600; border:0; border-radius:999px; padding:8px 16px; background:var(--link); color:#fff; }
    button.ghost { background:#fff; color:var(--link); border:2px solid var(--link); }
  </style>`;
  return page("Bluesky accounts", html);
}
