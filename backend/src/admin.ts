// Review page for news drafts: /admin
// Password-protected (Worker secret ADMIN_PASSWORD). The login sets a signed cookie for 180 days.

import type { Env } from "./index";
import { searchPhotos, reportDownload, sizedPhoto, PhotoSearchError, PER_SEARCH, type Candidate } from "./unsplash";

const COOKIE = "gaston_admin";

// The review page shows 6 photos at a time out of each stored search of PER_SEARCH.
// image_candidates_page counts these screens, from 1.
const PER_SCREEN = 6;
const SCREENS = PER_SEARCH / PER_SCREEN;
const screenStart = (screen: number) => ((Math.max(screen, 1) - 1) % SCREENS) * PER_SCREEN;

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
  image_keywords: string;
  image_candidates: string | null;
  image_candidates_page: number;
  image_choice: string;
  image_url: string | null;
  image_alt: string | null;
  image_credit_name: string | null;
  image_credit_url: string | null;
  image_crop_x: number;
  image_crop_y: number;
  image_crop_zoom: number;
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
  .photo { margin:12px 0; }
  /* Same 7:4 frame (350x200) as the app. */
  .crop { position:relative; width:100%; max-width:350px; aspect-ratio:7/4; overflow:hidden; border-radius:16px; background:#EEF0F6; }
  .crop img { position:absolute; left:0; top:0; max-width:none; display:block; user-select:none; -webkit-user-drag:none; }
  .cropping .crop { touch-action:none; cursor:grab; outline:2px solid var(--blue); outline-offset:2px; }
  .crop-tools, .cropping .photo-actions.main { display:none; }
  .cropping .crop-tools { display:block; max-width:350px; margin-top:10px; }
  .crop-tools input { width:100%; accent-color:var(--blue); }
  .credit { font-size:13px; color:var(--faint); margin-top:4px; }
  .credit a { color:var(--faint); }
  .strip { display:grid; grid-template-columns:repeat(3,1fr); gap:6px; }
  .strip button { padding:0; height:auto; border-radius:10px; overflow:hidden; background:none; }
  .strip img { width:100%; aspect-ratio:7/4; object-fit:cover; display:block; }
  .photo-actions { display:flex; gap:8px; margin-top:8px; flex-wrap:wrap; }
  .small { height:36px; font-size:14px; padding:0 12px; }
  .photo form { display:flex; gap:6px; margin-top:8px; }
  .photo form input { height:36px; padding:6px 10px; border-radius:10px; font-size:14px; }
  .label { font-size:14px; font-weight:600; color:var(--muted); margin-bottom:6px; }
</style>
</head><body><main>${content}</main>
<script>
  async function post(url, data) {
    const res = await fetch(url, { method: "POST", body: new URLSearchParams(data) }).catch(() => null);
    if (res && res.ok) return true;
    // Photo searches explain what went wrong; anything else gets the general message.
    const reason = res && res.headers.get("x-message") ? await res.text() : "That didn't work. Try again.";
    alert(reason);
    return false;
  }
  // Places a photo in its frame. x/y: 0-1 position of the overflow, z: zoom (same maths as the app).
  function layout(c) {
    const img = c.querySelector("img");
    if (!img.naturalWidth) return;
    const W = c.clientWidth, H = c.clientHeight;
    const s = Math.max(W / img.naturalWidth, H / img.naturalHeight) * c.dataset.z;
    const w = img.naturalWidth * s, h = img.naturalHeight * s;
    img.style.width = w + "px"; img.style.height = h + "px";
    img.style.left = -(w - W) * c.dataset.x + "px"; img.style.top = -(h - H) * c.dataset.y + "px";
  }
  const crops = [...document.querySelectorAll(".crop")];
  for (const c of crops) {
    const img = c.querySelector("img");
    img.addEventListener("load", () => layout(c));
    layout(c);
    let last = null;
    c.addEventListener("pointerdown", (e) => {
      if (!c.closest(".cropping")) return;
      e.preventDefault(); c.setPointerCapture(e.pointerId); last = [e.clientX, e.clientY];
    });
    c.addEventListener("pointermove", (e) => {
      if (!last) return;
      const clamp = (v) => Math.min(1, Math.max(0, v));
      const ox = img.offsetWidth - c.clientWidth, oy = img.offsetHeight - c.clientHeight;
      if (ox > 1) c.dataset.x = clamp(c.dataset.x - (e.clientX - last[0]) / ox);
      if (oy > 1) c.dataset.y = clamp(c.dataset.y - (e.clientY - last[1]) / oy);
      last = [e.clientX, e.clientY]; layout(c);
    });
    for (const t of ["pointerup", "pointercancel"]) c.addEventListener(t, () => { last = null; });
    c.closest(".photo").querySelector(".zoom").addEventListener("input", (e) => { c.dataset.z = e.target.value; layout(c); });
  }
  addEventListener("resize", () => crops.forEach(layout));
  document.addEventListener("submit", async (e) => {
    const f = e.target.closest("form.search");
    if (!f) return;
    e.preventDefault();
    if (await post(f.action, { action: "search", q: f.q.value })) location.reload();
  });
  document.addEventListener("click", async (e) => {
    const b = e.target.closest("button[data-act]");
    if (!b) return;
    const card = b.closest(".card");
    if (b.dataset.act === "edit") { card.classList.toggle("editing"); return; }
    if (b.dataset.act === "all") {
      if (confirm("Approve every draft for this day?") && await post(b.dataset.url, {})) location.reload();
      return;
    }
    if (b.dataset.act.startsWith("crop-")) {
      const p = b.closest(".photo"), c = p.querySelector(".crop"), zoom = p.querySelector(".zoom");
      const d = c.dataset;
      if (b.dataset.act === "crop-start") { c.saved = [d.x, d.y, d.z]; p.classList.add("cropping"); return; }
      if (b.dataset.act === "crop-cancel") { [d.x, d.y, d.z] = c.saved; zoom.value = d.z; layout(c); }
      else if (!await post(b.dataset.url, { action: "crop", x: d.x, y: d.y, zoom: d.z })) return;
      p.classList.remove("cropping");
      return;
    }
    if (b.dataset.act === "photo") {
      if (await post(b.dataset.url, { action: b.dataset.action, photo: b.dataset.photo || "" })) location.reload();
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
      ${photoBlock(row)}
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

function photoBlock(row: Row): string {
  const url = `/admin/articles/${encodeURIComponent(row.id)}/photo`;
  const btn = (action: string, label: string, cls = "edit small", photo = "") =>
    `<button class="${cls}" data-act="photo" data-action="${action}" data-photo="${esc(photo)}" data-url="${url}">${label}</button>`;
  if (row.image_choice === "chosen" && row.image_url) {
    return `<div class="photo">
      <div class="crop" data-x="${row.image_crop_x}" data-y="${row.image_crop_y}" data-z="${row.image_crop_zoom}"><img src="${esc(sizedPhoto(row.image_url, 2))}" alt="${esc(row.image_alt ?? "")}" draggable="false"></div>
      <div class="credit">Photo: <a href="${esc(row.image_credit_url ?? "")}" target="_blank">${esc(row.image_credit_name ?? "")}</a> / Unsplash</div>
      <div class="crop-tools">
        <label>Drag the photo to move it. Zoom:<input class="zoom" type="range" min="1" max="3" step="0.01" value="${row.image_crop_zoom}"></label>
        <div class="photo-actions"><button class="approve small" data-act="crop-save" data-url="${url}">Save crop</button><button class="edit small" data-act="crop-cancel">Cancel</button></div>
      </div>
      <div class="photo-actions main"><button class="edit small" data-act="crop-start">Adjust crop</button>${btn("reset", "Change photo")}${btn("none", "No photo")}</div>
    </div>`;
  }
  if (row.image_choice === "none") {
    return `<div class="photo"><div class="photo-actions">${btn("reset", "Add a photo")}</div></div>`;
  }
  const start = screenStart(row.image_candidates_page);
  const candidates = (row.image_candidates ? (JSON.parse(row.image_candidates) as Candidate[]) : []).slice(start, start + PER_SCREEN);
  const strip = candidates.length
    ? `<div class="strip">${candidates
        .map((c) => `<button data-act="photo" data-action="choose" data-photo="${esc(c.id)}" data-url="${url}"><img src="${esc(c.thumb)}" alt="${esc(c.alt)}" loading="lazy"></button>`)
        .join("")}</div>`
    : `<p class="empty">No photos found for "${esc(row.image_keywords)}".</p>`;
  return `<div class="photo">
    <div class="label">Pick a photo (tap one)</div>
    ${strip}
    <div class="photo-actions">${candidates.length ? btn("more", "More photos") : ""}${btn("none", "No photo")}</div>
    <form class="search" action="${url}"><input type="text" name="q" value="${esc(row.image_keywords)}" placeholder="Other keywords, in English"><button class="edit small" type="submit">Search</button></form>
  </div>`;
}

async function fillCandidates(env: Env, rows: Row[]): Promise<void> {
  if (!env.UNSPLASH_ACCESS_KEY) return;
  for (const row of rows) {
    if (row.image_choice !== "pending" || row.image_candidates !== null || !row.image_keywords || row.status === "rejected") continue;
    try {
      const found = await searchPhotos(env.UNSPLASH_ACCESS_KEY, row.image_keywords, 1);
      row.image_candidates = JSON.stringify(found);
      row.image_candidates_page = 1;
      await env.DB.prepare(`UPDATE articles SET image_candidates = ?, image_candidates_page = 1 WHERE id = ?`).bind(row.image_candidates, row.id).run();
    } catch {
      break; // rate limit or network: try again on the next page load
    }
  }
}

/** A failure the review page shows word for word. */
const photoMessage = (text: string) => new Response(text, { status: 422, headers: { "x-message": "1" } });

async function handlePhoto(request: Request, env: Env, id: string): Promise<Response> {
  const form = await request.formData();
  const action = String(form.get("action"));
  const row = await env.DB.prepare(`SELECT * FROM articles WHERE id = ?`).bind(id).first<Row>();
  if (!row) return new Response("not found", { status: 404 });
  const key = env.UNSPLASH_ACCESS_KEY;

  if (action === "none") {
    await env.DB.prepare(`UPDATE articles SET image_choice = 'none' WHERE id = ?`).bind(id).run();
  } else if (action === "reset") {
    await env.DB.prepare(`UPDATE articles SET image_choice = 'pending' WHERE id = ?`).bind(id).run();
  } else if (action === "choose") {
    const candidates: Candidate[] = row.image_candidates ? JSON.parse(row.image_candidates) : [];
    const c = candidates.find((x) => x.id === String(form.get("photo")));
    if (!c) return new Response("photo not found", { status: 400 });
    await env.DB.prepare(
      `UPDATE articles SET image_choice = 'chosen', image_id = ?, image_url = ?, image_alt = ?, image_credit_name = ?, image_credit_url = ?, image_crop_x = 0.5, image_crop_y = 0.5, image_crop_zoom = 1, updated_at = datetime('now') WHERE id = ?`,
    ).bind(c.id, c.url, c.alt, c.creditName, c.creditUrl, id).run();
    if (key) await reportDownload(key, c.downloadLocation);
  } else if (action === "crop") {
    const [x, y, zoom] = ["x", "y", "zoom"].map((k) => Number(form.get(k) ?? NaN));
    if (![x, y, zoom].every(Number.isFinite)) return new Response("bad crop", { status: 400 });
    const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
    await env.DB.prepare(`UPDATE articles SET image_crop_x = ?, image_crop_y = ?, image_crop_zoom = ?, updated_at = datetime('now') WHERE id = ?`)
      .bind(clamp(x, 0, 1), clamp(y, 0, 1), clamp(zoom, 1, 3), id).run();
  } else if (action === "more" || action === "search") {
    if (!key) return new Response("Unsplash key missing", { status: 500 });
    const query = action === "search" ? String(form.get("q") ?? "").trim() || row.image_keywords : row.image_keywords;
    let page = 1;
    let searchPage = 1;
    if (action === "more") {
      const stored = row.image_candidates ? (JSON.parse(row.image_candidates) as Candidate[]).length : 0;
      if (stored > screenStart(row.image_candidates_page) + PER_SCREEN) {
        // The next photos are already stored: no request needed.
        await env.DB.prepare(`UPDATE articles SET image_candidates_page = image_candidates_page + 1 WHERE id = ?`).bind(id).run();
        return new Response("ok");
      }
      searchPage = Math.ceil(Math.max(row.image_candidates_page, 1) / SCREENS) + 1;
      page = (searchPage - 1) * SCREENS + 1;
    }
    let found: Candidate[];
    try {
      found = await searchPhotos(key, query, searchPage);
    } catch (e) {
      if (e instanceof PhotoSearchError) return photoMessage(e.message);
      throw e;
    }
    if (!found.length) return photoMessage(action === "more" ? "No more photos for these words." : `No photos found for "${query}". Try other words.`);
    await env.DB.prepare(`UPDATE articles SET image_keywords = ?, image_candidates = ?, image_candidates_page = ?, image_choice = 'pending' WHERE id = ?`)
      .bind(query, JSON.stringify(found), page, id).run();
  } else {
    return new Response("bad action", { status: 400 });
  }
  return new Response("ok");
}

async function reviewPage(env: Env): Promise<Response> {
  const { results } = await env.DB.prepare(
    `SELECT * FROM articles WHERE date >= date('now', '-7 days') ORDER BY date DESC, position ASC`,
  ).all<Row>();
  await fillCandidates(env, results);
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

  const photo = path.match(/^\/admin\/articles\/([\w-]+)\/photo$/);
  if (photo && request.method === "POST") return handlePhoto(request, env, photo[1]);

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
