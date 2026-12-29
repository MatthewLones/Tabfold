# Private iPhone registration

This optional Cloudflare Worker is separate from the app, ledger, and MCP host. It collects a nickname and iPhone UDID for private ad hoc testing. It issues no certificate, installs no management payload, has no Apple account credentials, and never adds a device to an Apple team. Do not use this for App Store or TestFlight distribution.

Generate unique random INVITE and OWNER values (at least 24 URL-safe characters each). Put these in a private JSON file outside the repository, alongside HOST_NAME (the organizer), ORIGIN (the exact HTTPS Worker origin without a trailing slash), CLOSE and PURGE (ISO 8601 timestamps in UTC with CLOSE before PURGE). Protect the file as a password. Use a unique Worker name in wrangler.jsonc on a new account.

Deploy from this directory with `wrangler deploy --secrets-file /private/path/registration.json`. Send only the URL formed by ORIGIN followed by /i/ and INVITE. Keep it in a private channel. Anyone with this URL can submit unverified data. Rotate INVITE if needed. Closing registration stops new forms. Outstanding profiles can report for up to ten minutes. A storage alarm removes signup records at PURGE. Cloudflare infrastructure and backups have their own retention periods.

Open the invite in Safari. The optional unsigned [Apple profile service request](https://developer.apple.com/library/archive/documentation/NetworkingInternet/Conceptual/iPhoneOTAConfiguration/profile-service/profile-service.html) asks for UDID alone. Review it in Settings. Skip the profile and use Finder if you prefer or if iOS restricts profile installation. The short-lived receipt cookie stores a random reference. The server discards the incoming envelope after extracting the ID and matching the single-use challenge. Neither method proves device ownership. Confirm submissions privately before registering devices with Apple.

For the private list, POST a form to /owner with the access field set to OWNER. The response is HTML, or use format=json. To remove a device from the registration list add the remove field with its uppercase UDID. This has no effect on Apple registrations. Keep the owner key out of URLs, logs, and shared files.

Use `python3 verify.py /private/path/registration.json` with httpx installed to exercise a deployment with synthetic IDs. The check removes its test rows and verifies access control and duplicate handling. The iOS callback is simulated. For local development use Wrangler dev with a private dotenv file and the exact local ORIGIN.
