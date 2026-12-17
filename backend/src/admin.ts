// Review page for news drafts: /admin
// Password-protected (Worker secret ADMIN_PASSWORD). The login sets a signed cookie for 180 days.

import type { Env } from "./index";

const COOKIE = "gaston_admin";

type Row = {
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
  edited: number;
};

async function sign(secret: string): Promise<string> {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode("gaston-admin-v1"));
  return [...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function isAuthed(request: Request, env: Env): Promise<boolean> {
  if (!env.ADMIN_PASSWORD) return false;
  const cookie = request.headers.get("cookie") ?? "";
  const value = cookie.split(/;\s*/).find((c) => c.startsWith(`${COOKIE}=`))?.slice(COOKIE.length + 1);
  return Boolean(value) && value === (await sign(env.ADMIN_PASSWORD));
}

const esc = (s: string) =>
  s.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");

const paragraphs = (body: string) =>
  body
    .split(/\n\s*\n/)
    .map((p) => `<p>${esc(p.trim()).replaceAll("\n", "<br>")}</p>`)
    .join("");

function page(title: string, content: string): Response {
  const html = `<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="Gaston review">
<meta name="robots" content="noindex">
<title>${esc(title)}</title>
<style>
  :root { --ink:#141A33; --muted:#5E6889; --faint:#8A93B2; --line:#E4E7F0; --bg:#F6F7FB; --card:#fff;
          --green:#1F8A4C; --green-bg:#E6F5EC; --red:#C0392B; --red-bg:#FBEAE8; --blue:#2F5BEA; }
  * { box-sizing:border-box; }
  body { margin:0; font:16px/1.5 -apple-system, system-ui, sans-serif; color:var(--ink); background:var(--bg);
         padding: env(safe-area-inset-top) 0 env(safe-area-inset-bottom); }
  main { max-width:640px; margin:0 auto; padding:16px; }
  h1 { font-size:24px; margin:8px 0 4px; }
  .sub { color:var(--muted); margin:0 0 16px; }
  .day { display:flex; align-items:center; justify-content:space-between; margin:24px 0 8px; gap:8px; }
  .day h2 { font-size:18px; margin:0; }
  .card { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:16px; margin-bottom:12px; }
  .card.approved { border-color:#BFE3CD; }
  .card.rejected { opacity:.55; }
  .meta { display:flex; flex-wrap:wrap; gap:6px; margin-bottom:8px; }
  .tag { font-size:14px; padding:2px 8px; border-radius:6px; background:#EEF0F6; color:var(--muted); }
  .tag.heavy { background:var(--red-bg); color:var(--red); }
  .tag.positive { background:var(--green-bg); color:var(--green); }
  .tag.status-approved { background:var(--green-bg); color:var(--green); }
  .tag.status-rejected { background:var(--red-bg); color:var(--red); }
  .card h3 { font-size:20px; margin:0 0 6px; line-height:1.3; }
  .stand { font-weight:600; margin:0 0 8px; }
  .body p { margin:0 0 10px; }
  .sources { font-size:14px; color:var(--muted); }
  .sources a { color:var(--blue); }
  .actions { display:flex; gap:8px; margin-top:12px; }
  button, .btn { font:inherit; font-weight:600; border:0; border-radius:12px; height:44px; padding:0 16px; cursor:pointer; }
  .approve { background:var(--green); color:#fff; flex:1; }
  .reject { background:var(--red-bg); color:var(--red); }
  .edit { background:#EEF0F6; color:var(--ink); }
  .all { background:var(--ink); color:#fff; height:36px; font-size:14px; }
  form.editor { display:none; margin-top:12px; }
  .editing form.editor { display:block; }
  .editing .view { display:none; }
  label { display:block; font-size:14px; font-weight:600; color:var(--muted); margin:8px 0 4px; }
  input[type=text], input[type=password], textarea { width:100%; font:inherit; color:var(--ink); border:1.5px solid var(--line);
         border-radius:16px; padding:12px 14px; background:#fff; }
  textarea { min-height:320px; }
  input:focus, textarea:focus { outline:none; border:2px solid var(--blue); }
  .empty { color:var(--faint); }
  .summary { font-size:14px; color:var(--muted); }
</style>
</head><body><main>${content}</main>
<script>
  async function post(url, data) {
    const res = await fetch(url, { method: "POST", body: new URLSearchParams(data) });
    if (!res.ok) { alert("That didn't work. Try again."); return false; }
    return true;
  }
  document.addEventListener("click", async (e) => {
    const b = e.target.closest("button[data-act]");
    if (!b) return;
    const card = b.closest(".card");
    if (b.dataset.act === "edit") { card.classList.toggle("editing"); return; }
    if (b.dataset.act === "all") {
      if (confirm("Approve every draft for this day?") && await post(b.dataset.url, {})) location.reload();
      return;
    }
    if (await post(b.dataset.url, { status: b.dataset.act })) location.reload();
  });
</script>
</body></html>`;
  return new Response(html, { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
}

function loginPage(message = ""): Response {
  return page(
    "Gaston review",
    `<h1>Gaston review</h1>
     <p class="sub">${message ? esc(message) : "Enter the review password."}</p>
     <form method="post" action="/admin/login">
       <input type="password" name="password" autocomplete="current-password" autofocus>
       <div class="actions"><button class="approve" type="submit">Sign in</button></div>
     </form>`,
  );
}

function card(row: Row): string {
  const sources = (JSON.parse(row.sources || "[]") as { outlet: string; url: string }[])
    .map((s) => `<a href="${esc(s.url)}" target="_blank" rel="noopener">${esc(s.outlet)}</a>`)
    .join(" · ");
  const statusTag = row.status === "draft" ? "" : `<span class="tag status-${row.status}">${row.status === "approved" ? "Approved" : "Rejected"}</span>`;
  const base = `/admin/articles/${encodeURIComponent(row.id)}`;
  return `<article class="card ${row.status}" id="${esc(row.id)}">
    <div class="view">
      <div class="meta">
        ${statusTag}
        <span class="tag">${esc(row.topic)}</span>
        <span class="tag ${esc(row.tone)}">${esc(row.tone)}</span>
        <span class="tag">${row.word_count} words</span>
        ${row.edited ? '<span class="tag">edited</span>' : ""}
      </div>
      <h3>${esc(row.title)}</h3>
      <p class="stand">${esc(row.standfirst)}</p>
      <div class="body">${paragraphs(row.body)}</div>
      <div class="sources">Sources: ${sources || "none"}</div>
      <div class="actions">
        ${row.status !== "approved" ? `<button class="approve" data-act="approved" data-url="${base}/status">Approve</button>` : `<button class="edit" data-act="draft" data-url="${base}/status">Undo approval</button>`}
        ${row.status !== "rejected" ? `<button class="reject" data-act="rejected" data-url="${base}/status">Reject</button>` : `<button class="edit" data-act="draft" data-url="${base}/status">Undo</button>`}
        <button class="edit" data-act="edit">Edit</button>
      </div>
    </div>
    <form class="editor" method="post" action="${base}">
      <label>Title</label><input type="text" name="title" value="${esc(row.title)}">
      <label>Standfirst</label><input type="text" name="standfirst" value="${esc(row.standfirst)}">
      <label>Text</label><textarea name="body">${esc(row.body)}</textarea>
      <div class="actions">
        <button class="approve" type="submit">Save</button>
        <button class="edit" type="button" data-act="edit">Cancel</button>
      </div>
    </form>
  </article>`;
}

async function reviewPage(env: Env): Promise<Response> {
  const { results } = await env.DB.prepare(
    `SELECT * FROM articles WHERE date >= date('now', '-7 days') ORDER BY date DESC, position ASC`,
  ).all<Row>();
  if (!results.length) {
    return page("Gaston review", `<h1>Gaston review</h1><p class="empty">No articles in the last 7 days yet. Drafts arrive every night around 22:00 (Brasília time).</p>`);
  }
  const byDate = new Map<string, Row[]>();
  for (const r of results) byDate.set(r.date, [...(byDate.get(r.date) ?? []), r]);
  let html = `<h1>Gaston review</h1><p class="sub">Approved articles appear in the app right away.</p>`;
  for (const [date, rows] of byDate) {
    const drafts = rows.filter((r) => r.status === "draft").length;
    const approved = rows.filter((r) => r.status === "approved").length;
    const label = new Date(`${date}T12:00:00Z`).toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long" });
    html += `<div class="day"><h2>${label}</h2>${drafts ? `<button class="all" data-act="all" data-url="/admin/dates/${date}/approve-all">Approve all</button>` : ""}</div>
      <p class="summary">${rows.length} articles · ${approved} approved · ${drafts} to review</p>
      ${rows.map(card).join("")}`;
  }
  return page("Gaston review", html);
}

export async function handleAdmin(request: Request, env: Env, path: string): Promise<Response> {
  if (!env.ADMIN_PASSWORD) return loginPage("The review password isn't set up yet (GitHub secret ADMIN_PASSWORD).");

  if (path === "/admin/login" && request.method === "POST") {
    const form = await request.formData();
    if (form.get("password") !== env.ADMIN_PASSWORD) return loginPage("Wrong password. Try again.");
    return new Response(null, {
      status: 303,
      headers: {
        location: "/admin",
        "set-cookie": `${COOKIE}=${await sign(env.ADMIN_PASSWORD)}; Path=/admin; Max-Age=15552000; HttpOnly; Secure; SameSite=Strict`,
      },
    });
  }

  if (!(await isAuthed(request, env))) return loginPage();

  if (path === "/admin" && request.method === "GET") return reviewPage(env);

  const status = path.match(/^\/admin\/articles\/([\w-]+)\/status$/);
  if (status && request.method === "POST") {
    const value = String((await request.formData()).get("status"));
    if (!["approved", "rejected", "draft"].includes(value)) return new Response("bad status", { status: 400 });
    await env.DB.prepare(`UPDATE articles SET status = ?, reviewed_at = datetime('now'), updated_at = datetime('now') WHERE id = ?`)
      .bind(value, status[1])
      .run();
    return new Response("ok");
  }

  const all = path.match(/^\/admin\/dates\/(\d{4}-\d{2}-\d{2})\/approve-all$/);
  if (all && request.method === "POST") {
    await env.DB.prepare(`UPDATE articles SET status = 'approved', reviewed_at = datetime('now'), updated_at = datetime('now') WHERE date = ? AND status = 'draft'`)
      .bind(all[1])
      .run();
    return new Response("ok");
  }

  const edit = path.match(/^\/admin\/articles\/([\w-]+)$/);
  if (edit && request.method === "POST") {
    const form = await request.formData();
    const body = String(form.get("body") ?? "").trim();
    await env.DB.prepare(
      `UPDATE articles SET title = ?, standfirst = ?, body = ?, word_count = ?, edited = 1, updated_at = datetime('now') WHERE id = ?`,
    )
      .bind(String(form.get("title") ?? "").trim(), String(form.get("standfirst") ?? "").trim(), body, body.split(/\s+/).filter(Boolean).length, edit[1])
      .run();
    return new Response(null, { status: 303, headers: { location: `/admin#${edit[1]}` } });
  }

  return new Response("not found", { status: 404 });
}
