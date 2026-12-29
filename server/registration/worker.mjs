import {DurableObject} from "cloudflare:workers";
import {escapeHTML, join, page, profile, received, reply, retry} from "./pages.mjs";

const idFormat = /^(?:[a-f0-9]{8}-[a-f0-9]{16}|[a-f0-9]{40})$/i;
const secret = (actual, expected) => {
  if (!expected || expected.length < 24 || actual?.length !== expected.length) return false;
  const encoder = new TextEncoder();
  const a = encoder.encode(actual), b = encoder.encode(expected);
  return a.length === b.length && crypto.subtle.timingSafeEqual(a,b);
};
const deny = () => reply("Not found",404);
const closed = () => page("Registration closed","<p>Ask the organizer for a new link.</p>",410);
const timeout = 10 * 60_000;

async function read(req, max) {
  const reader = req.body?.getReader();
  if (!reader || Number(req.headers.get("Content-Length")) > max) throw new Error();
  const decoder = new TextDecoder();
  let text = "", total = 0;
  while (true) {
    const part = await reader.read();
    if (part.done) return text + decoder.decode();
    if ((total += part.value.length) > max) throw new Error();
    text += decoder.decode(part.value, {stream:true});
  }
}

// Treat both entry methods as volunteered, unverified data. Never authorize a
// device or grant app access based on this response. Ignore the CMS envelope.
function readDevice(body, nonce) {
  const xml = body.match(/<plist\b[^>]*>[\s\S]*?<\/plist>/g);
  if (xml?.length !== 1) return null;
  const pairs = [...xml[0].matchAll(/<key>\s*(UDID|CHALLENGE)\s*<\/key>\s*<string>\s*([0-9a-f-]{1,64})\s*<\/string>/gi)];
  const fields = Object.fromEntries(pairs.map(m => [m[1].toUpperCase(),m[2]]));
  if (pairs.length !== 2 || fields.CHALLENGE !== nonce || !idFormat.test(fields.UDID)) return null;
  return fields.UDID.toUpperCase();
}

export default {
  async fetch(req, env) {
    try {
      const url = new URL(req.url);
      if (url.origin !== env.ORIGIN || url.search) return deny();
      const from = req.headers.get("Origin");
      if (from && from !== env.ORIGIN && from !== "null") return deny();
      if (!(await env.TRAFFIC.limit({key:req.headers.get("CF-Connecting-IP") || "local"})).success)
        return reply("Please try again later.",429);
      const path = url.pathname, method = req.method;
      if (path === "/thanks" && method === "GET") return received();
      const invite = path.startsWith("/i/") && secret(path.slice(3),env.INVITE);
      const close = Date.parse(env.CLOSE), purge = Date.parse(env.PURGE);
      if (!(close < purge)) return deny();
      if (invite) {
        if (Date.now() >= close) return closed();
        if (method === "GET" || method === "HEAD") return join(close,purge,env.HOST_NAME);
        if (method !== "POST") return deny();
      } else if (path === "/owner" && method === "POST") {
        // Local owner shortcut submits its secret in a POST body, never a URL.
        const form = new URLSearchParams(await read(req,512));
        if (!secret(form.get("access"),env.OWNER)) return deny();
        const remove = form.get("remove");
        if (remove && !idFormat.test(remove)) return deny();
        const stub = env.SIGNUPS.getByName("private");
        return await stub.owner(remove, form.get("format") === "json");
      } else if (!(method === "POST" && /^\/submit\/[a-f0-9-]{36}$/.test(path)) &&
                 !(method === "GET" && path === "/status")) return deny();
      if (Date.now() >= purge) return closed();
      return await env.SIGNUPS.getByName("private").fetch(req);
    } catch { return retry(); }
  }
};

export class Signups extends DurableObject {
  constructor(ctx, env) {
    super(ctx,env);
    this.sql = ctx.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS pending(nonce TEXT PRIMARY KEY,receipt TEXT,name TEXT,expires INTEGER)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS phones(udid TEXT PRIMARY KEY,name TEXT,source TEXT,added INTEGER)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS receipts(receipt TEXT PRIMARY KEY,expires INTEGER)");
  }

  async schedule() {
    const next = Math.min(Date.parse(this.env.PURGE), Date.now()+timeout);
    const current = await this.ctx.storage.getAlarm();
    if (current == null || current > next) await this.ctx.storage.setAlarm(next);
  }

  async alarm() {
    const now = Date.now();
    if (now >= Date.parse(this.env.PURGE)) {
      await this.ctx.storage.deleteAll();
      return;
    }
    this.sql.exec("DELETE FROM pending WHERE expires<=?",now);
    this.sql.exec("DELETE FROM receipts WHERE expires<=?",now);
    const more = this.sql.exec("SELECT 1 FROM pending UNION ALL SELECT 1 FROM receipts LIMIT 1").toArray().length;
    await this.ctx.storage.setAlarm(Math.min(Date.parse(this.env.PURGE),now+(more ? timeout : 86400000)));
  }

  owner(remove, json) {
    if (Date.now() >= Date.parse(this.env.PURGE)) return closed();
    if (remove) this.sql.exec("DELETE FROM phones WHERE udid=?",remove);
    const rows = this.sql.exec("SELECT * FROM phones ORDER BY added").toArray();
    if (json) return reply(JSON.stringify(rows),200,{"Content-Type":"application/json"});
    return page("iPhone registrations",`<p>${rows.length} device(s). Confirm names with friends before registering with Apple. These submissions are unverified.</p>` +
      rows.map(row => `<section><b>${escapeHTML(row.name)}</b><p><code>${escapeHTML(row.udid)}</code></p>
      <small>${row.source} · ${new Date(row.added).toUTCString()}</small></section>`).join(""));
  }

  add(id, name, source) {
    if (this.sql.exec("SELECT count(*) AS n FROM phones").one().n >= 100) return false;
    this.sql.exec("INSERT OR IGNORE INTO phones VALUES (?,?,?,?)",id,name,source,Date.now());
    return true;
  }

  async fetch(req) {
    const path = new URL(req.url).pathname;
    if (path === "/status") {
      const receipt = req.headers.get("Cookie")?.match(/(?:^|;\s*)__Host-receipt=([a-f0-9-]{36})(?:;|$)/)?.[1];
      if (receipt && this.sql.exec("SELECT 1 FROM receipts WHERE receipt=? AND expires>?",receipt,Date.now()).toArray().length)
        return received();
      return page("No recent confirmation","<p>Return to the same Safari browser after approving the profile. If you still don’t see confirmation, use the manual option or contact the organizer.</p>");
    }
    if (path.startsWith("/submit/")) {
      const nonce = path.slice(8);
      const id = readDevice(await read(req,65536),nonce);
      if (!id || Date.now() >= Date.parse(this.env.PURGE)) return retry();
      const ok = this.ctx.storage.transactionSync(() => {
        const pending = this.sql.exec("SELECT * FROM pending WHERE nonce=? AND expires>?",nonce,Date.now()).toArray()[0];
        if (!pending || !this.add(id,pending.name,"Profile")) return false;
        this.sql.exec("DELETE FROM pending WHERE nonce=?",nonce);
        this.sql.exec("INSERT INTO receipts VALUES (?,?)",pending.receipt,Date.now()+1800000);
        return true;
      });
      if (!ok) return retry();
      return reply(null,301,{Location:this.env.ORIGIN+"/thanks"});
    }

    const form = new URLSearchParams(await read(req,2048));
    const name = (form.get("name") || "").trim().normalize("NFC");
    if (!/^[\p{L}\p{N}][\p{L}\p{M}\p{N} .’'_-]{0,39}$/u.test(name))
      return page("Check your name","<p>Go back and enter a short name using letters and numbers.</p>",400);
    await this.schedule();
    if (Date.now() >= Date.parse(this.env.CLOSE)) return closed();
    if (form.get("method") === "manual") {
      const id = (form.get("udid") || "").trim().toUpperCase();
      if (!idFormat.test(id)) return page("Check the UDID","<p>Go back and paste the full UDID from Finder. A serial number won’t work.</p>",400);
      return this.add(id,name,"Manual") ? received() : closed();
    }
    if (form.get("method") !== "profile" || this.sql.exec("SELECT count(*) AS n FROM pending").one().n >= 200)
      return retry();
    const nonce = crypto.randomUUID(), receipt = crypto.randomUUID();
    this.sql.exec("INSERT INTO pending VALUES (?,?,?,?)",nonce,receipt,name,Date.now()+timeout);
    return profile(this.env.ORIGIN,nonce,receipt,this.env.HOST_NAME);
  }
}
