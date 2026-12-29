export const escapeHTML = value => String(value).replace(/[&<>"']/g, x =>
  ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[x]);

export function reply(body, status = 200, headers = {}) {
  return new Response(body, {status, headers:{
    "Content-Type":"text/html; charset=utf-8",
    "Content-Security-Policy":"default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
    "Cache-Control":"private, no-store", "Referrer-Policy":"no-referrer",
    "Strict-Transport-Security":"max-age=31536000", "X-Content-Type-Options":"nosniff",
    "X-Robots-Tag":"noindex, nofollow, noarchive", ...headers
  }});
}

export function page(title, content, status = 200, headers = {}) {
  return reply(`<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>${title} · Edensplit</title>
<style>
*{box-sizing:border-box}html{color-scheme:dark;background:#080809;color:#fafafa;font:17px/1.45 -apple-system,BlinkMacSystemFont,system-ui,sans-serif}
body{max-width:520px;margin:auto;padding:36px 22px 54px}header{font-size:23px;font-weight:800;letter-spacing:-.05em;margin-bottom:36px}
h1{font-size:32px;line-height:1.1;letter-spacing:-.04em;margin:0 0 14px}p,li{color:#c4c4cb}b,strong{color:white}
section{background:#1c1c1f;border-radius:24px;padding:20px;margin:20px 0}label,summary{font-weight:600}
input,button{font:inherit;color:white;border:0;border-radius:16px;padding:14px;width:100%;margin-top:8px;background:#313135}
button{background:#0974e7;font-weight:650;cursor:pointer;border-radius:28px;margin-top:16px}
summary,a{color:#64b8ff;cursor:pointer}ol{padding-left:24px}li{margin-bottom:10px}
small,footer{font-size:14px;line-height:1.45;color:#aaaab3}footer{margin-top:28px}
details{margin-top:18px}code{user-select:all;overflow-wrap:anywhere;color:#8fd6ff;font-size:16px}
</style><body><header>Edensplit</header><main><h1>${title}</h1>${content}</main></body></html>`,status,headers);
}

export function join(close, purge, host) {
  const date = ms => new Date(ms).toLocaleDateString("en-CA", {dateStyle:"long", timeZone:"UTC"});
  return page("Register your iPhone", `
<p>${escapeHTML(host)} needs your iPhone’s device ID (UDID) to include it in the private Edensplit build. The app download and your group invite come separately.</p>
<section><form method="post">
<label for="name">First name or nickname</label>
<input name="name" id="name" required maxlength="40" autocomplete="off" placeholder="Your nickname">
<p>Open this page in <b>Safari on your iPhone</b>. Downloading sends your name. Approving the profile shares your UDID with the organizer.</p>
<button name="method" value="profile">Download iPhone profile</button>
<ol><li>Tap <b>Allow</b> when Safari asks to download.</li>
<li>Within 8 minutes, open <b>Settings → Profile Downloaded</b>.</li>
<li>Review <b>Edensplit Device ID</b>. Only install if you trust the organizer and the request is for your device ID alone.</li></ol>
<small>This profile is unsigned. It requests only the UDID. It does not install a management system, VPN or certificate. If you’re unsure or iOS blocks it, leave security protections on and use the manual option.</small>
<details><summary>Already shared it? Check receipt</summary><p><a href="/status">Check this browser’s last request</a></p></details>
<details><summary>Enter the UDID without a profile</summary>
<p>Connect your iPhone to your Mac. In Finder select the iPhone, then click the serial number or device details until the UDID appears. Copy it here.</p>
<label for="udid">iPhone UDID</label>
<input id="udid" name="udid" maxlength="40" autocomplete="off" autocapitalize="none" spellcheck="false">
<button name="method" value="manual">Share ID with the organizer</button></details>
</form></section>
<footer>For iPhones only. Android users can skip this. This private link closes ${date(close)} UTC. Registration records on this Cloudflare service are scheduled for deletion on ${date(purge)} UTC. The organizer may register your ID with Apple for testing. Contact the organizer for corrections or removal from this list. No expense data is accessible here.</footer>`);
}

export const received = () => page("Device ID received", "<p>Thanks! The organizer can now include your iPhone in the next private build. You’ll get the app separately. You can close this page.</p>");
export const retry = () => page("Please try again", "<p>Reopen the original link and try again in Safari, or use the manual option with Finder.</p>",400);

export function profile(origin, nonce, receipt, host) {
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>PayloadType</key><string>Profile Service</string>
<key>PayloadVersion</key><integer>1</integer>
<key>PayloadIdentifier</key><string>app.tabfold.registration</string>
<key>PayloadUUID</key><string>${crypto.randomUUID()}</string>
<key>PayloadDisplayName</key><string>Edensplit Device ID</string>
<key>PayloadOrganization</key><string>Edensplit · ${escapeHTML(host)}</string>
<key>PayloadDescription</key><string>Share this iPhone’s UDID with ${escapeHTML(host)} for private Edensplit testing.</string>
<key>PayloadContent</key><dict>
<key>URL</key><string>${escapeHTML(origin)}/submit/${nonce}</string>
<key>DeviceAttributes</key><array><string>UDID</string></array>
<key>Challenge</key><string>${nonce}</string>
</dict></dict></plist>`;
  return reply(xml,200,{"Content-Type":"application/x-apple-aspen-config",
    "Content-Disposition":'attachment; filename="Edensplit.mobileconfig"',
    "Set-Cookie":`__Host-receipt=${receipt}; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=1800`});
}
