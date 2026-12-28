import { DurableObject } from "cloudflare:workers";
import { validateGroup, appendEntry, addMember } from "./ledger.mjs";
import { mcp } from "./mcp.mjs";

const routes = new Map([
  ["/group", "GET"], ["/groups", "POST"], ["/entries", "POST"],
  ["/keys", "POST"], ["/members", "POST"], ["/mcp", "POST"], ["/health", "GET"],
]);
const encoder = new TextEncoder();
const hash = value => crypto.subtle.digest("SHA-256", encoder.encode(value));

function reply(body, status = 200) {
  const headers = {
    "Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff",
    "Strict-Transport-Security": "max-age=31536000",
  };
  if (status === 401) headers["WWW-Authenticate"] = "Bearer";
  if (status === 429) headers["Retry-After"] = "60";
  if (body === null) return new Response(null, { status: 202, headers });
  return Response.json(body, { status, headers });
}
const deny = (status = 401) => reply({ detail: "Request refused." }, status);
function check(ok, status) {
  if (!ok) throw Object.assign(new Error("Request refused."), { status });
}

async function bodyJSON(request, max) {
  check(request.headers.get("Content-Type")?.split(";")[0].trim() === "application/json", 415);
  check(Number(request.headers.get("Content-Length") || 0) <= max, 413);
  check(request.body, 400);
  const reader = request.body.getReader();
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let text = "", bytes = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    bytes += value.byteLength;
    check(bytes <= max, 413);
    text += decoder.decode(value, { stream: true });
  }
  return JSON.parse(text + decoder.decode());
}

export default {
  async fetch(request, env) {
    const { pathname, protocol, origin } = new URL(request.url);
    if (protocol !== "https:" && !["localhost", "127.0.0.1"].includes(new URL(request.url).hostname)) return deny(403);
    const browser = request.headers.get("Origin");
    if (browser && browser !== origin) return deny(403);
    if (!routes.has(pathname)) return deny(404);
    if (routes.get(pathname) !== request.method) return deny(405);
    try {
      const key = request.headers.get("CF-Connecting-IP") || "local";
      if (!(await env.TRAFFIC.limit({ key })).success) return deny(429);
      if (pathname === "/health") return reply({ status: "ok" });
      const bearer = request.headers.get("Authorization") || "";
      if (!/^Bearer [A-Za-z0-9_-]{32,128}$/.test(bearer)) return deny();
      if (pathname === "/groups") {
        const setup = env.TABFOLD_SETUP;
        if (!setup || setup.length < 32 ||
            !crypto.subtle.timingSafeEqual(await hash(bearer.slice(7)), await hash(setup))) return deny();
      }
      // One serialized SQLite writer for this small private deployment.
      return await env.LEDGER.getByName("tabfold-v1").fetch(request);
    } catch {
      return deny(503);
    }
  },
};

export class Ledger extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS books (id TEXT PRIMARY KEY, metadata TEXT NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS grants (digest BLOB PRIMARY KEY, book TEXT NOT NULL, person TEXT NOT NULL, agent INTEGER NOT NULL, UNIQUE(book,person,agent))");
    this.sql.exec("CREATE TABLE IF NOT EXISTS events (book TEXT NOT NULL, seq INTEGER NOT NULL, data TEXT NOT NULL, PRIMARY KEY(book,seq))");
  }

  async fetch(request) {
    const path = new URL(request.url).pathname;
    try {
      const digest = await hash(request.headers.get("Authorization").slice(7));
      const emptyMcp = path === "/mcp" && (!request.body || request.headers.get("Content-Length") === "0");
      const input = request.method === "POST" && !emptyMcp
        ? await bodyJSON(request, path === "/groups" ? 8388608 : 65536) : null;
      // Finish all asynchronous work before the grant check. Revocation, validation
      // and the resulting writes cannot interleave with another request.
      let key;
      if (path === "/groups" || path === "/keys") {
        const token = btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32))))
          .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
        key = { token, digest: await hash(token) };
      }
      const result = this.ctx.storage.transactionSync(() => this.execute(path, digest, input, key));
      return reply(result);
    } catch (err) {
      if (err instanceof SyntaxError || err instanceof TypeError) return deny(400);
      return deny([400,401,403,409,413,415,422].includes(err.status) ? err.status : 503);
    }
  }

  issue(id, person, agent, revoke, key) {
    this.sql.exec("DELETE FROM grants WHERE book=? AND person=? AND (agent=? OR ?=0)",
      id, person, Number(agent), Number(agent));
    if (revoke) return { token: "" };
    this.sql.exec("INSERT INTO grants VALUES (?,?,?,?)", key.digest, id, person, Number(agent));
    return { token: key.token };
  }

  execute(path, digest, input, key) {
    if (path === "/groups") {
      const { entries, ...group } = validateGroup(input);
      check(!this.sql.exec("SELECT 1 FROM books WHERE id=?", group.id).toArray().length, 409);
      this.sql.exec("INSERT INTO books VALUES (?,?)", group.id, JSON.stringify(group));
      entries.forEach((e, i) => this.sql.exec("INSERT INTO events VALUES (?,?,?)", group.id, i+1, JSON.stringify(e)));
      return this.issue(group.id, group.me, false, false, key);
    }
    const [grant] = this.sql.exec("SELECT metadata,person,agent FROM grants JOIN books ON book=id WHERE digest=?", digest).toArray();
    check(grant, 401);
    const agent = !!grant.agent;
    const group = JSON.parse(grant.metadata);
    group.me = grant.person;
    if (path === "/keys") {
      check(!agent, 403);
      check(input && typeof input.person === "string" && typeof input.agent === "boolean" &&
        (!Object.hasOwn(input,"revoke") || typeof input.revoke === "boolean") &&
        Object.keys(input).every(k => ["person","agent","revoke"].includes(k)), 422);
      check(input.agent ? input.person === group.me :
        group.me === group.people[0] && group.people.slice(1).includes(input.person), 403);
      return this.issue(group.id, input.person, input.agent, input.revoke, key);
    }
    if (path === "/mcp") check(agent, 403);
    if (path === "/members") {
      const roster = addMember(group, input, agent);
      if (roster !== group.people) {
        group.people = roster;
        this.sql.exec("UPDATE books SET metadata=? WHERE id=?", JSON.stringify(group), group.id);
      }
    }
    group.entries = [];
    for (const row of this.sql.exec("SELECT data FROM events WHERE book=? ORDER BY seq", group.id))
      group.entries.push(JSON.parse(row.data));
    const append = raw => {
      const entry = appendEntry(group, raw, agent);
      if (entry) {
        this.sql.exec("INSERT INTO events VALUES (?,?,?)", group.id, group.entries.length+1, JSON.stringify(entry));
        group.entries.push(entry);
      }
      return group;
    };
    if (path === "/group" || path === "/members") return group;
    if (path === "/entries") return append(input);
    if (path === "/mcp") return mcp(input, group, append);
    return null;
  }
}
