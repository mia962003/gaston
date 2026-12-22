// Accounts and backup.
//
// POST /v1/auth/apple        { identityToken }        → { token, email, created }
// POST /v1/auth/email/start  { email }                → sends a 6-digit code (valid 10 minutes)
// POST /v1/auth/email/verify { email, code }          → { token, email, created }
// GET  /v1/backup            (Bearer token)           → { data, updatedAt } or 404
// PUT  /v1/backup            (Bearer token) { ... }   → saves the app's words, cards and packs
// POST /v1/auth/signout      (Bearer token)
// DELETE /v1/account         (Bearer token)           → deletes the account and its backup
//
// Codes are emailed through Gmail (GMAIL_USER + GMAIL_APP_PASSWORD secrets) or, later,
// any SMTP server (SMTP_HOST, SMTP_PORT): switching is a matter of changing those secrets.

import { connect } from "cloudflare:sockets";

export interface AccountEnv {
  DB: D1Database;
  GMAIL_USER?: string;
  GMAIL_APP_PASSWORD?: string;
  SMTP_HOST?: string;
  SMTP_PORT?: string;
  MAIL_FROM?: string;
}

const APPLE_AUDIENCES = ["com.miapellegrini.gaston", "com.miapellegrini.gaston.dev"];
const HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const out = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: HEADERS });

const enc = new TextEncoder();
async function sha256(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", enc.encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function randomToken(): string {
  const b = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...b)).replace(/[+/=]/g, (c) => ({ "+": "-", "/": "_", "=": "" })[c]!);
}
function b64urlDecode(s: string): Uint8Array {
  const p = s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4);
  return Uint8Array.from(atob(p), (c) => c.charCodeAt(0));
}
const normEmail = (e: unknown) => (typeof e === "string" ? e.trim().toLowerCase() : "");
const validEmail = (e: string) => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e) && e.length <= 254;

async function newSession(env: AccountEnv, userId: string): Promise<string> {
  const token = randomToken();
  await env.DB.prepare("INSERT INTO sessions (token_hash, user_id) VALUES (?, ?)").bind(await sha256(token), userId).run();
  return token;
}

async function userFor(request: Request, env: AccountEnv): Promise<{ id: string; email: string | null } | null> {
  const m = /^Bearer (.+)$/.exec(request.headers.get("authorization") ?? "");
  if (!m) return null;
  return env.DB.prepare("SELECT u.id, u.email FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token_hash = ?")
    .bind(await sha256(m[1])).first<{ id: string; email: string | null }>();
}

// MARK: Apple

async function verifyApple(idToken: string): Promise<{ sub: string; email?: string } | null> {
  const parts = idToken.split(".");
  if (parts.length !== 3) return null;
  const header = JSON.parse(new TextDecoder().decode(b64urlDecode(parts[0])));
  const claims = JSON.parse(new TextDecoder().decode(b64urlDecode(parts[1])));
  const keys = (await (await fetch("https://appleid.apple.com/auth/keys")).json()) as { keys: (JsonWebKey & { kid: string })[] };
  const jwk = keys.keys.find((k) => k.kid === header.kid);
  if (!jwk || header.alg !== "RS256") return null;
  const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, b64urlDecode(parts[2]), enc.encode(`${parts[0]}.${parts[1]}`));
  if (!ok) return null;
  if (claims.iss !== "https://appleid.apple.com" || !APPLE_AUDIENCES.includes(claims.aud)) return null;
  if (typeof claims.exp !== "number" || claims.exp * 1000 < Date.now()) return null;
  return { sub: String(claims.sub), email: typeof claims.email === "string" ? claims.email.toLowerCase() : undefined };
}

// MARK: Email

async function sendMail(env: AccountEnv, to: string, subject: string, text: string): Promise<boolean> {
  const user = env.GMAIL_USER, pass = env.GMAIL_APP_PASSWORD;
  if (!user || !pass) return false;
  const host = env.SMTP_HOST ?? "smtp.gmail.com";
  const port = Number(env.SMTP_PORT ?? 465);
  const from = env.MAIL_FROM ?? `Gaston <${user}>`;
  const socket = connect({ hostname: host, port }, { secureTransport: "on", allowHalfOpen: false });
  const writer = socket.writable.getWriter();
  const reader = socket.readable.getReader();
  let buffer = "";
  const read = async (): Promise<string> => {
    // one SMTP reply (possibly multi-line: "250-..." then "250 ...")
    while (true) {
      const lines = buffer.split("\r\n");
      for (let i = 0; i < lines.length - 1; i++) {
        if (/^\d{3} /.test(lines[i])) {
          const reply = lines.slice(0, i + 1).join("\n");
          buffer = lines.slice(i + 1).join("\r\n");
          return reply;
        }
      }
      const { value, done } = await reader.read();
      if (done) throw new Error("smtp closed");
      buffer += new TextDecoder().decode(value);
    }
  };
  const send = async (line: string, expect: string) => {
    await writer.write(enc.encode(line + "\r\n"));
    const r = await read();
    if (!r.startsWith(expect)) throw new Error(`smtp: ${r.slice(0, 80)}`);
  };
  try {
    if (!(await read()).startsWith("220")) return false;
    await send("EHLO gaston.app", "250");
    await send("AUTH PLAIN " + btoa(`\0${user}\0${pass}`), "235");
    await send(`MAIL FROM:<${user}>`, "250");
    await send(`RCPT TO:<${to}>`, "250");
    await send("DATA", "354");
    const body = [
      `From: ${from}`, `To: <${to}>`, `Subject: ${subject}`, "MIME-Version: 1.0",
      "Content-Type: text/plain; charset=utf-8", "Content-Transfer-Encoding: 8bit", "",
      ...text.split("\n").map((l) => (l.startsWith(".") ? "." + l : l)), ".",
    ].join("\r\n");
    await send(body, "250");
    await writer.write(enc.encode("QUIT\r\n"));
    return true;
  } catch {
    return false;
  } finally {
    try { await socket.close(); } catch {}
  }
}

async function startEmail(env: AccountEnv, email: string): Promise<Response> {
  if (!validEmail(email)) return out({ error: "invalid_email" }, 400);
  const now = Date.now();
  const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM email_codes WHERE email = ? AND created_at > ?")
    .bind(email, now - 3600_000).first<{ n: number }>();
  if ((recent?.n ?? 0) >= 5) return out({ error: "too_many_codes" }, 429);
  const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 1_000_000).padStart(6, "0");
  const sent = await sendMail(env, email, `${code} is your Gaston code`,
    `Bonjour,\n\nYour Gaston code is ${code}. It works for 10 minutes.\n\nIf you didn't ask for it, you can ignore this email.\n\nGaston`);
  if (!sent) return out({ error: "email_unavailable" }, 503);
  await env.DB.prepare("DELETE FROM email_codes WHERE email = ? AND expires_at < ?").bind(email, now).run();
  await env.DB.prepare("INSERT INTO email_codes (email, code_hash, expires_at, created_at) VALUES (?, ?, ?, ?)")
    .bind(email, await sha256(`${email}:${code}`), now + 600_000, now).run();
  return out({ ok: true });
}

async function verifyEmail(env: AccountEnv, email: string, code: string): Promise<Response> {
  const row = await env.DB.prepare("SELECT rowid, code_hash, expires_at, attempts FROM email_codes WHERE email = ? ORDER BY created_at DESC LIMIT 1")
    .bind(email).first<{ rowid: number; code_hash: string; expires_at: number; attempts: number }>();
  if (!row || row.expires_at < Date.now()) return out({ error: "code_expired" }, 400);
  if (row.attempts >= 5) return out({ error: "too_many_attempts" }, 429);
  if (row.code_hash !== (await sha256(`${email}:${code}`))) {
    await env.DB.prepare("UPDATE email_codes SET attempts = attempts + 1 WHERE rowid = ?").bind(row.rowid).run();
    return out({ error: "wrong_code" }, 400);
  }
  await env.DB.prepare("DELETE FROM email_codes WHERE email = ?").bind(email).run();
  let user = await env.DB.prepare("SELECT id FROM users WHERE email = ?").bind(email).first<{ id: string }>();
  const created = !user;
  if (!user) {
    user = { id: crypto.randomUUID() };
    await env.DB.prepare("INSERT INTO users (id, email) VALUES (?, ?)").bind(user.id, email).run();
  }
  return out({ token: await newSession(env, user.id), email, created });
}

// MARK: Router

export async function handleAccounts(request: Request, env: AccountEnv, path: string): Promise<Response | null> {
  const body = async () => { try { return (await request.json()) as Record<string, unknown>; } catch { return {}; } };

  if (path === "/v1/auth/apple" && request.method === "POST") {
    const { identityToken } = await body();
    if (typeof identityToken !== "string") return out({ error: "missing_token" }, 400);
    const apple = await verifyApple(identityToken).catch(() => null);
    if (!apple) return out({ error: "invalid_token" }, 401);
    let user = await env.DB.prepare("SELECT id, email FROM users WHERE apple_sub = ?").bind(apple.sub).first<{ id: string; email: string | null }>();
    const created = !user;
    if (!user && apple.email) {
      // same person signed in with an emailed code before
      const byEmail = await env.DB.prepare("SELECT id, email FROM users WHERE email = ?").bind(apple.email).first<{ id: string; email: string | null }>();
      if (byEmail) {
        await env.DB.prepare("UPDATE users SET apple_sub = ? WHERE id = ?").bind(apple.sub, byEmail.id).run();
        user = byEmail;
      }
    }
    if (!user) {
      user = { id: crypto.randomUUID(), email: apple.email ?? null };
      await env.DB.prepare("INSERT INTO users (id, email, apple_sub) VALUES (?, ?, ?)").bind(user.id, user.email, apple.sub).run();
    }
    return out({ token: await newSession(env, user.id), email: user.email, created: created && !!user });
  }
  if (path === "/v1/auth/email/start" && request.method === "POST") return startEmail(env, normEmail((await body()).email));
  if (path === "/v1/auth/email/verify" && request.method === "POST") {
    const b = await body();
    const code = typeof b.code === "string" ? b.code.replace(/\D/g, "") : "";
    if (code.length !== 6) return out({ error: "wrong_code" }, 400);
    return verifyEmail(env, normEmail(b.email), code);
  }

  const needsUser = path === "/v1/backup" || path === "/v1/account" || path === "/v1/auth/signout";
  if (!needsUser) return null;
  const user = await userFor(request, env);
  if (!user) return out({ error: "signed_out" }, 401);

  if (path === "/v1/auth/signout" && request.method === "POST") {
    const m = /^Bearer (.+)$/.exec(request.headers.get("authorization") ?? "")!;
    await env.DB.prepare("DELETE FROM sessions WHERE token_hash = ?").bind(await sha256(m[1])).run();
    return out({ ok: true });
  }
  if (path === "/v1/backup" && request.method === "GET") {
    const row = await env.DB.prepare("SELECT data, updated_at FROM backups WHERE user_id = ?").bind(user.id).first<{ data: string; updated_at: string }>();
    if (!row) return out({ error: "no_backup" }, 404);
    return new Response(`{"updatedAt":${JSON.stringify(row.updated_at)},"data":${row.data}}`, { headers: HEADERS });
  }
  if (path === "/v1/backup" && request.method === "PUT") {
    const text = await request.text();
    if (text.length > 1_500_000) return out({ error: "too_large" }, 413);
    try { JSON.parse(text); } catch { return out({ error: "invalid_json" }, 400); }
    await env.DB.prepare("INSERT INTO backups (user_id, data, updated_at) VALUES (?, ?, datetime('now')) ON CONFLICT(user_id) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at")
      .bind(user.id, text).run();
    return out({ ok: true });
  }
  if (path === "/v1/account" && request.method === "DELETE") {
    await env.DB.batch([
      env.DB.prepare("DELETE FROM backups WHERE user_id = ?").bind(user.id),
      env.DB.prepare("DELETE FROM sessions WHERE user_id = ?").bind(user.id),
      env.DB.prepare("DELETE FROM users WHERE id = ?").bind(user.id),
    ]);
    return out({ ok: true });
  }
  return out({ error: "method_not_allowed" }, 405);
}
