import { handleAccountsAdmin } from "./admin-posts";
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

export const esc = (s: string) =>
  s.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");

const paragraphs = (body: string) =>
  body
    .split(/\n\s*\n/)
    .map((p) => `<p>${esc(p.trim()).replaceAll("\n", "<br>")}</p>`)
    .join("");

export function page(title: string, content: string, login = false): Response {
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
          --green:#1F8A4C; --green-bg:#E6F5EC; --red:#C0392B; --red-bg:#FBEAE8; --blue:#2F5BEA;
          --selected:#DEE7FF; --link:#19339E; --todo:#D96B00; }
  * { box-sizing:border-box; }
  body { margin:0; font:16px/1.5 -apple-system, system-ui, sans-serif; color:var(--ink); background:var(--bg);
         padding-bottom: env(safe-area-inset-bottom); }
  main { max-width:640px; margin:0 auto; padding:16px; }
  body.login main { padding-top:calc(16px + env(safe-area-inset-top)); }
  /* Calendar bar: one week by default, the whole month when opened. */
  #bar { position:sticky; top:0; z-index:5; background:var(--card); border-bottom:1px solid var(--line);
         padding:calc(4px + env(safe-area-inset-top)) 12px 6px; }
  #bar > div { max-width:616px; margin:0 auto; }
  .bar-top { display:flex; align-items:center; }
  .bar-top button { white-space:nowrap; height:40px; border-radius:12px; background:none; color:var(--ink); }
  .bar-top .step { width:40px; padding:0; display:grid; place-items:center; }
  .bar-top .month { padding:0 8px; display:flex; align-items:center; gap:4px; }
  .bar-top .month svg { transition:transform .15s; }
  .open .month svg { transform:rotate(180deg); }
  .bar-top .todo { margin-left:auto; height:36px; padding:0 12px; font-size:14px; background:#EEF0F6; display:flex; align-items:center; gap:8px;
                   font-variant-numeric:tabular-nums; }
  .bar-top .todo[aria-pressed=true] { background:var(--selected); color:var(--link); }
  .grid { display:grid; grid-template-columns:repeat(7,1fr); text-align:center; }
  .grid span { font-size:12px; line-height:16px; color:var(--muted); }
  .grid button { height:44px; padding:0 0 10px; border-radius:12px; background:none; color:var(--ink); position:relative;
                 font-variant-numeric:tabular-nums; }
  .grid button:disabled { color:var(--faint); font-weight:400; cursor:default; }
  .grid button.today { color:var(--blue); font-weight:700; }
  .grid button[aria-pressed=true] { background:var(--selected); color:var(--link); }
  .dot { width:7px; height:7px; border-radius:50%; background:var(--green); flex:none; }
  .dot.pending { background:var(--todo); }
  .grid .dot { position:absolute; left:50%; bottom:7px; margin-left:-3.5px; }
  .step:disabled { opacity:.3; cursor:default; }
  button:focus-visible { outline:2px solid var(--blue); outline-offset:1px; }
  button:not(:disabled):active { opacity:.7; }
  #list[aria-busy=true] { opacity:.45; pointer-events:none; transition:opacity .15s .1s; }
  .card { scroll-margin-top:calc(124px + env(safe-area-inset-top)); }
  #toast { position:fixed; left:16px; right:16px; bottom:calc(16px + env(safe-area-inset-bottom)); max-width:400px; margin:0 auto; z-index:6;
           background:var(--ink); color:#fff; border-radius:16px; padding:6px 6px 6px 16px; display:flex; align-items:center; justify-content:space-between; }
  #toast[hidden] { display:none; }
  #toast button { background:none; color:#C4D4FF; }
  h1 { font-size:24px; margin:8px 0 4px; }
  .sub { color:var(--muted); margin:0 0 16px; }
  .day { display:flex; align-items:center; justify-content:space-between; margin:0 0 12px; gap:8px; min-height:40px; }
  .card + .day { margin-top:28px; }
  .day h2 { font-size:18px; line-height:1.3; margin:0; }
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
  .empty { color:var(--muted); }
  .summary { font-size:14px; color:var(--muted); margin:0; }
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
  .photo form input { height:36px; padding:6px 10px; border-radius:10px; } /* 16px text: iPhones zoom in on smaller fields */
  .label { font-size:14px; font-weight:600; color:var(--muted); margin-bottom:6px; }
  /* Approved articles fold down to their title; "See more" opens them again. */
  .fold { display:none; width:100%; height:auto; min-height:40px; padding:0; background:none; color:var(--ink);
          text-align:left; align-items:center; gap:10px; }
  .card.approved .fold { display:flex; }
  .fold .ok { width:24px; height:24px; border-radius:50%; background:var(--green-bg); color:var(--green); display:grid; place-items:center; flex:none; }
  .sr { position:absolute; width:1px; height:1px; overflow:hidden; clip:rect(0 0 0 0); }
  .fold-title { flex:1; min-width:0; font-size:17px; line-height:1.3; }
  .fold .more { font-size:14px; color:var(--link); white-space:nowrap; display:flex; align-items:center; gap:2px; }
  .fold .more svg { width:18px; height:18px; transition:transform .15s; }
  .card.approved:not(.expanded) { padding:10px 16px; }
  .card.approved:not(.expanded) .view, .card.approved:not(.expanded) form.editor { display:none; }
  .card.approved .view h3, .card.approved .meta .status-approved { display:none; }
  .card.approved.expanded .fold { margin-bottom:10px; }
  .card.expanded .fold .more svg { transform:rotate(180deg); }
  /* "N to review" lands on the article left. */
  .card.flash { animation:flash 1.4s ease-out; }
  @keyframes flash { from { box-shadow:0 0 0 3px var(--blue); } to { box-shadow:0 0 0 3px transparent; } }
  .back img { width:42px; height:24px; object-fit:cover; border-radius:5px; display:block; }
  .photo-actions .back { display:flex; align-items:center; gap:8px; padding-left:6px; }
</style>
</head><body${login ? ' class="login"' : ""}>${login ? `<main>${content}</main>` : content}
<div id="toast" role="status" hidden><span></span><button type="button">Undo</button></div>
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
  function setupCrops() {
  for (const c of document.querySelectorAll(".crop")) {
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
  }
  addEventListener("resize", () => document.querySelectorAll(".crop").forEach(layout));

  // ---- Calendar bar and moving between days ----
  const $ = (id) => document.getElementById(id);
  const list = $("list");
  let state = null;   // { today, day, view, days: { "2026-12-20": articles left to review } }
  let shown = null;   // a date in the week or month on screen
  const DAY = 864e5, parse = (d) => new Date(d + "T00:00:00Z"), iso = (d) => d.toISOString().slice(0, 10);
  const addDays = (d, n) => iso(new Date(+parse(d) + n * DAY));
  const monday = (d) => addDays(d, -((parse(d).getUTCDay() + 6) % 7));
  const name = (d, o) => parse(d).toLocaleDateString("en-GB", { timeZone: "UTC", ...o });
  const here = () => state.view === "pending" ? "/admin?view=pending" : "/admin?day=" + state.day;

  function drawCalendar() {
    const open = $("bar").classList.contains("open");
    const month = shown.slice(0, 7);
    const first = monday(open ? month + "-01" : shown);
    const monthEnd = iso(new Date(Date.UTC(+month.slice(0, 4), +month.slice(5), 0)));
    const last = open ? addDays(monday(monthEnd), 6) : addDays(first, 6);
    const known = Object.keys(state.days).sort();
    const title = open ? shown : addDays(first, 3);
    $("month").firstChild.textContent = name(title, title.slice(0, 4) === state.today.slice(0, 4) ? { month: "long" } : { month: "short", year: "numeric" });
    $("month").setAttribute("aria-expanded", open);
    $("prev").disabled = !known.some((d) => d < (open ? month + "-01" : first));
    $("next").disabled = !known.some((d) => d > (open ? monthEnd : last));
    const unit = open ? " month" : " week";
    $("prev").setAttribute("aria-label", "Previous" + unit); $("next").setAttribute("aria-label", "Next" + unit);
    let html = ["M", "T", "W", "T", "F", "S", "S"].map((d) => "<span aria-hidden=true>" + d + "</span>").join("");
    for (let d = first; d <= last; d = addDays(d, 1)) {
      if (open && d.slice(0, 7) !== month) { html += "<i></i>"; continue; }
      const left = state.days[d], has = left !== undefined;
      const label = name(d, { weekday: "long", day: "numeric", month: "long" }) + (has ? (left ? ", " + left + " to review" : ", all reviewed") : ", no articles");
      html += '<button type="button" data-day="' + d + '" aria-label="' + label + '" aria-pressed="' + (state.view === "day" && d === state.day) + '"' +
        (d === state.today ? ' class="today"' : "") + (has ? "" : " disabled") + ">" + +d.slice(8) +
        (has ? '<b class="dot' + (left ? " pending" : "") + '"></b>' : "") + "</button>";
    }
    $("days").innerHTML = html;
    const left = known.reduce((n, d) => n + state.days[d], 0);
    $("todo").innerHTML = '<b class="dot' + (left ? " pending" : "") + '"></b>' + (left ? left + " to review" : "All reviewed");
    $("todo").setAttribute("aria-pressed", state.view === "pending");
  }

  const expanded = new Set(); // approved articles opened with "See more"
  function setFold(c, open) {
    c.classList.toggle("expanded", open);
    const f = c.querySelector(".fold");
    f.setAttribute("aria-expanded", open);
    f.querySelector(".more span").textContent = open ? "See less" : "See more";
    if (open) { expanded.add(c.id); c.querySelectorAll(".crop").forEach(layout); } else expanded.delete(c.id);
  }
  /** Scrolls to the first article still to review and makes it blink once. */
  function jumpToDraft() {
    const c = list.querySelector(".card.draft");
    if (!c) return;
    c.scrollIntoView({ behavior: "smooth", block: "start" });
    c.classList.remove("flash"); void c.offsetWidth; c.classList.add("flash");
  }
  let visit = 0;
  /** Loads a view and swaps it in without reloading the page. Returns false if it failed. */
  async function load(url) {
    const mine = ++visit;
    list.setAttribute("aria-busy", "true");
    const res = await fetch(url).catch(() => null);
    const html = res && res.ok ? await res.text() : null;
    if (mine !== visit) return false; // another day was tapped meanwhile
    list.removeAttribute("aria-busy");
    if (!html) { alert("Couldn't load this page. Check your connection and try again."); return false; }
    const doc = new DOMParser().parseFromString(html, "text/html");
    if (!doc.getElementById("state")) { location.reload(); return false; } // signed out
    list.innerHTML = doc.getElementById("list").innerHTML;
    state = JSON.parse(doc.getElementById("state").textContent);
    for (const id of expanded) { const c = $(id); if (c && c.classList.contains("approved")) setFold(c, true); else expanded.delete(id); }
    setupCrops();
    return true;
  }
  const refresh = async () => { if (await load(here())) drawCalendar(); };
  async function go(next, push = true) {
    const before = state;
    state = { ...state, ...next };
    if (state.view === "day") shown = state.day;
    drawCalendar(); // show the choice at once, the articles follow
    const url = here(), mine = visit + 1;
    if (await load(url)) {
      if (push) history.pushState(null, "", url);
      if (state.view === "day") shown = state.day;
      scrollTo(0, 0);
    } else if (mine === visit) { state = before; if (state.view === "day") shown = state.day; } else return false;
    drawCalendar();
    return true;
  }
  let toastTimer;
  function toast(text, undo) {
    const el = $("toast");
    el.firstChild.textContent = text;
    el.lastChild.onclick = () => { el.hidden = true; undo(); };
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 6000);
  }
  if (list) {
    state = JSON.parse($("state").textContent);
    shown = state.day;
    history.replaceState(null, "", here() + location.hash);
    setupCrops();
    drawCalendar();
    addEventListener("popstate", () => {
      const q = new URLSearchParams(location.search);
      go(q.get("view") === "pending" ? { view: "pending" } : { view: "day", day: q.get("day") || state.day }, false);
    });
    $("bar").addEventListener("click", (e) => {
      const b = e.target.closest("button");
      if (!b) return;
      const open = $("bar").classList.contains("open");
      if (b.dataset.day) { $("bar").classList.remove("open"); go({ view: "day", day: b.dataset.day }); return; }
      if (b.id === "todo") {
        $("bar").classList.remove("open");
        if (state.view === "pending") { go({ view: "day" }); return; }
        const left = Object.values(state.days).reduce((n, v) => n + v, 0);
        // Everything left is on the day on screen: stay here and go to it. Otherwise list them all.
        if (left && state.days[state.day] === left) jumpToDraft();
        else go({ view: "pending" }).then((ok) => { if (ok) jumpToDraft(); });
        return;
      }
      if (b.id === "month") $("bar").classList.toggle("open");
      else {
        const n = b.id === "next" ? 1 : -1;
        shown = open ? iso(new Date(Date.UTC(+shown.slice(0, 4), +shown.slice(5, 7) - 1 + n, 1))) : addDays(monday(shown), 7 * n + 3);
      }
      drawCalendar();
    });
  }
  document.addEventListener("submit", async (e) => {
    const ed = e.target.closest("form.editor");
    if (ed) {
      e.preventDefault();
      if (await post(ed.action, new FormData(ed))) refresh();
      return;
    }
    const f = e.target.closest("form.search");
    if (!f) return;
    e.preventDefault();
    if (await post(f.action, { action: "search", q: f.q.value })) refresh();
  });
  document.addEventListener("click", async (e) => {
    const b = e.target.closest("button[data-act]");
    if (!b) return;
    const card = b.closest(".card");
    if (b.dataset.act === "edit") { card.classList.toggle("editing"); return; }
    if (b.dataset.act === "fold") { setFold(card, !card.classList.contains("expanded")); return; }
    if (b.dataset.act === "all") {
      if (confirm("Approve every draft for this day?") && await post(b.dataset.url, {})) refresh();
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
      if (await post(b.dataset.url, { action: b.dataset.action, photo: b.dataset.photo || "" })) refresh();
      return;
    }
    const url = b.dataset.url, act = b.dataset.act;
    b.disabled = true;
    if (!await post(url, { status: act })) { b.disabled = false; return; }
    if (state.view !== "pending") {
      const id = card.id, from = card.offsetHeight;
      if (act === "approved") expanded.delete(id);
      await refresh();
      const now = $(id);
      if (act === "approved" && now) { // shrink down to the title
        now.style.overflow = "hidden";
        now.animate([{ height: from + "px" }, { height: now.offsetHeight + "px" }], { duration: 300, easing: "cubic-bezier(.2,.9,.3,1)" })
          .finished.then(() => { now.style.overflow = ""; }, () => {});
      }
      return;
    }
    // The article leaves this list: move to the next one, and allow a change of mind.
    const cards = [...list.querySelectorAll(".card")], at = cards.indexOf(card);
    const next = cards[at + 1] || cards[at - 1];
    await refresh();
    const target = next && $(next.id);
    if (target) target.scrollIntoView(); else scrollTo(0, 0);
    toast(act === "approved" ? "Article approved." : "Article rejected.", async () => {
      if (!await post(url, { status: "draft" })) return;
      await refresh();
      if ($(card.id)) $(card.id).scrollIntoView();
    });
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
    true,
  );
}

function card(row: Row): string {
  const sources = (JSON.parse(row.sources || "[]") as { outlet: string; url: string }[])
    .map((s) => `<a href="${esc(s.url)}" target="_blank" rel="noopener">${esc(s.outlet)}</a>`)
    .join(" · ");
  const statusTag = row.status === "draft" ? "" : `<span class="tag status-${row.status}">${row.status === "approved" ? "Approved" : "Rejected"}</span>`;
  const base = `/admin/articles/${encodeURIComponent(row.id)}`;
  const fold = row.status === "approved"
    ? `<button type="button" class="fold" data-act="fold" aria-expanded="false"><span class="ok" title="Approved"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"/></svg><span class="sr">Approved: </span></span><span class="fold-title">${esc(row.title)}</span><span class="more"><span>See more</span>${CHEVRON("m6 9 6 6 6-6")}</span></button>`
    : "";
  return `<article class="card ${row.status}" id="${esc(row.id)}">
    ${fold}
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
  // The last chosen photo stays stored while another one is looked for, so it can come back in one tap.
  const back = row.image_url
    ? `<button class="edit small back" data-act="photo" data-action="restore" data-url="${url}"><img src="${esc(thumbUrl(row.image_url))}" alt="">Back to previous photo</button>`
    : "";
  if (row.image_choice === "none") {
    return `<div class="photo"><div class="photo-actions">${back}${btn("reset", "Add a photo")}</div></div>`;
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
    <div class="photo-actions">${back}${candidates.length ? btn("more", "More photos") : ""}${btn("none", "No photo")}</div>
    <form class="search" action="${url}"><input type="text" name="q" value="${esc(row.image_keywords)}" placeholder="Other keywords, in English"><button class="edit small" type="submit">Search</button></form>
  </div>`;
}

function thumbUrl(photoUrl: string): string {
  try {
    const u = new URL(photoUrl);
    u.searchParams.set("w", "120");
    return u.toString();
  } catch {
    return photoUrl;
  }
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
  } else if (action === "restore") {
    // Back to the photo chosen before: its id, credit and crop were never cleared.
    if (!row.image_url) return photoMessage("There's no previous photo for this article.");
    await env.DB.prepare(`UPDATE articles SET image_choice = 'chosen', updated_at = datetime('now') WHERE id = ?`).bind(id).run();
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

const CHEVRON = (d: string) =>
  `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"/></svg>`;

/** One day (?day=YYYY-MM-DD), or every article still to review (?view=pending).
 *  The calendar bar is drawn in the browser from the JSON in #state. */
async function reviewPage(env: Env, params: URLSearchParams): Promise<Response> {
  const { results: days } = await env.DB.prepare(
    `SELECT date, COUNT(*) AS total, SUM(status = 'draft') AS pending FROM articles GROUP BY date ORDER BY date DESC`,
  ).all<{ date: string; total: number; pending: number }>();
  const today = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Paris" }).format(new Date());
  const view = params.get("view") === "pending" ? "pending" : "day";
  // Without a valid day: the newest one with something left to review, else the newest one.
  const day = (days.find((d) => d.date === params.get("day")) ?? days.find((d) => d.pending > 0) ?? days[0])?.date ?? today;

  const { results } =
    view === "pending"
      ? await env.DB.prepare(`SELECT * FROM articles WHERE status = 'draft' ORDER BY date DESC, position ASC`).all<Row>()
      : await env.DB.prepare(`SELECT * FROM articles WHERE date = ? ORDER BY position ASC`).bind(day).all<Row>();
  await fillCandidates(env, results);

  let html = `<p class="sub"><a href="/admin/accounts">Bluesky accounts and reported posts →</a></p>`;
  for (const d of days) {
    const rows = results.filter((r) => r.date === d.date);
    if (!rows.length) continue;
    const label = new Date(`${d.date}T12:00:00Z`).toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long" });
    const approved = rows.filter((r) => r.status === "approved").length;
    const rejected = rows.filter((r) => r.status === "rejected").length;
    const summary = [d.pending ? `${d.pending} to review` : "", approved ? `${approved} approved` : "", rejected ? `${rejected} rejected` : ""];
    html += `<div class="day"><div><h2>${label}</h2><p class="summary">${summary.filter(Boolean).join(" · ")}</p></div>${
      d.pending ? `<button class="all" data-act="all" data-url="/admin/dates/${d.date}/approve-all">Approve all</button>` : ""
    }</div>${rows.map(card).join("")}`;
  }
  html ||= `<p class="empty">${days.length ? "Nothing left to review." : "No articles yet."} New drafts arrive every night around 22:00 (Brasília time).</p>`;

  const state = { today, day, view, days: Object.fromEntries(days.map((d) => [d.date, d.pending])) };
  return page(
    "Gaston review",
    `<header id="bar">
      <div class="bar-top">
        <button type="button" class="step" id="prev">${CHEVRON("m15 18-6-6 6-6")}</button>
        <button type="button" class="month" id="month" aria-controls="days"><span></span>${CHEVRON("m6 9 6 6 6-6")}</button>
        <button type="button" class="step" id="next">${CHEVRON("m9 18 6-6-6-6")}</button>
        <button type="button" class="todo" id="todo"></button>
      </div>
      <div class="grid" id="days"></div>
    </header>
    <main id="list">${html}</main>
    <script type="application/json" id="state">${JSON.stringify(state)}</script>`,
  );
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

  if (path === "/admin" && request.method === "GET") return reviewPage(env, new URL(request.url).searchParams);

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
    return new Response(null, { status: 303, headers: { location: `/admin?day=${edit[1].slice(0, 10)}#${edit[1]}` } });
  }

  if (path.startsWith("/admin/accounts") || path.startsWith("/admin/post-reports")) {
    const res = await handleAccountsAdmin(request, env, path);
    if (res) return res;
  }

  return new Response("not found", { status: 404 });
}
