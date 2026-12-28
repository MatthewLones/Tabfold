# edensplit on Cloudflare Workers

This deployment serves the iPhone, Android and MCP clients from one HTTPS origin. A SQLite-backed Durable Object stores group metadata, ordered events and key digests. Each write checks the caller’s grant and updates SQLite in one synchronous transaction. Only a host with the setup code can create a group. A member key belongs to one group and one person. Agent keys have narrower permissions.

This is an alternative to running the Python server. Each installation has its own database. Use one origin for all participants in a shared group. Existing local groups stay local until their owner explicitly shares them. Photos stay on each device.

## Deploy a private host

Use a Cloudflare account with a workers.dev subdomain. Install Node and Wrangler 4, sign in with `wrangler login`, and run these commands from this directory. The Worker name must be unused on your account on the first deployment. If necessary, choose a different name in `wrangler.jsonc`. Keep the name and the Durable Object binding stable for future updates.

```sh
umask 077
python3 -c 'import secrets; print("TABFOLD_SETUP=" + secrets.token_urlsafe(32))' > .env.host
wrangler deploy --secrets-file .env.host
```

Generate the secret once. Keep it in a password manager. The **host setup code** is the deployed HTTPS origin without a trailing slash followed by `#` and the secret value, excluding the variable name. Keep this code out of source control, tickets and chat. Use `wrangler deploy` for code-only updates. Rotate a leaked setup secret with `wrangler secret put TABFOLD_SETUP`. Existing device and agent grants remain usable until replaced or revoked separately.

Visit `/health` for service status. An unauthenticated request to `/group` should return 401. In edensplit, open **… → Share group**, paste the setup code, and choose **Share this group**. Issue individual invitations from **… → Invitations**. Friends paste their invitation in **Profile → Join a group**. See [agent setup](../../README.md#connect-an-mcp-agent) for MCP access.

## Test

From the repository root run `node --test server/cloud/*.test.mjs`. The integration test uses the [Swift and Kotlin test prerequisites](../../android/README.md#tests) and the Python environment from the [server guide](../../README.md#sharing).

For an isolated test, create a development secret and start Wrangler from this directory.

```sh
umask 077
python3 -c 'import secrets; print("TABFOLD_SETUP=" + secrets.token_urlsafe(32))' > .dev.vars
wrangler dev --local --ip 127.0.0.1 --port 8874
```

From the repository root run `.venv/bin/python server/cloud/verify.py`. To test a deployed instance you control, add `--host-file /private/path/to/host-code.txt`. The file must contain only the complete setup code. This check creates two synthetic groups on the selected service and leaves them in storage. Their credentials are discarded. The test covers phone sync, equal splits, corrections, transfers, history exports, two simultaneous MCP sessions and key revocation.

## Limits and privacy

The configuration uses [Workers Free](https://developers.cloudflare.com/workers/platform/limits/) and [SQLite Durable Objects](https://developers.cloudflare.com/durable-objects/platform/pricing/). Quotas apply across the account. Requests can fail when quotas are exhausted. Each device refreshes its open group every eight seconds and reads the complete ledger. Long histories increase database reads and processing time. This is intended for a small private group.

The Worker rejects cross-origin browser requests and limits requests by IP per Cloudflare location. Logs are disabled in the Worker configuration. Host administrators can read stored ledgers. Anyone with a member or agent credential can read that group. There is no end-to-end encryption, self-service owner recovery or group deletion. Keep independent CSV or JSON exports and protect them like private financial records.
