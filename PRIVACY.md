# Edensplit privacy policy

Updated December 28, 2026

Edensplit helps people split expenses on iPhone and Android. You can keep a group on your phone, share it through a host you trust or join someone else’s group. You can use the app without creating an Edensplit account. The app has no advertising or third-party analytics SDKs.

## What stays on your phone

The app stores your groups, member names, expenses, income, repayments, corrections and splits so it can show your history and calculate balances. It also remembers your selected group and whether you’ve completed onboarding. Shared groups have a local copy for offline viewing. The app stores your access credentials so you can reconnect.

The app saves copies of photos and receipts you choose or capture. These images stay out of group sync, agent tools and ledger exports. You can remove a saved copy from the group album. That leaves the original in your photo library. Your device’s backup and photo services may keep separate copies.

## Shared groups

When you share a group, the app sends the group name, member names, currency, group icon and full ledger to the server in your host setup code. The ledger includes dates, amounts, descriptions, payers, splits, transfers, authors, agent activity and corrections. Joining a group uses the server in your invitation. The app contacts that server to refresh the group and save changes.

The host stores the group and access records to synchronize devices and check permissions. The Edensplit hosted service runs on Cloudflare. Groups can also use an independently operated server. Hosts and infrastructure providers process network information such as your IP address to deliver requests and limit abuse. Ask the group owner which host they use before joining.

**The host administrator and anyone with a working group code can read the ledger.** Shared groups are not end-to-end encrypted. New members can see entries from before they joined. Ask everyone before sharing. Send invitations privately. Issuing a replacement invitation invalidates that member’s previous phone and agent keys on the server.

## Optional AI access

Creating a key alone does not send the ledger to an AI provider. If you give a key to an assistant or third-party service, it can read the group’s names, balances and entire history, including future entries. It can add expenses paid by you without another prompt on your phone. It cannot edit earlier entries, record repayments or invite members.

Get everyone’s permission first and review the provider’s data practices. Under **Agent access**, select **Revoke agent access** to stop future use of your key. A new key also replaces your old one. Revoking access leaves existing ledger entries and any data already copied by the provider intact.

## Retention and removal

Edensplit keeps your history until the underlying data is removed. Corrections add new records. Archiving hides a group from the active list and keeps its records. To clear the local ledger, delete the app and its data from your device. This may permanently remove your only copy of local groups and photos. A shared group remains on its host and on other members’ phones.

To request access, correction or removal of shared data, contact your group owner or host administrator privately. The app has no self-service deletion for a hosted ledger. Host retention and backup practices may vary. You can save the original ordered ledger from **Export history**. Anyone who receives an export can read it, and you control where you save or send it.

## Private iPhone testing

The separate, optional registration website collects a nickname and device identifier (UDID) for private iPhone distribution. The organizer can register that identifier with Apple. The form shows the retention dates for the registration list. Contact the organizer privately for removal. Removing a registration from that list does not remove it from Apple’s developer records. The app itself does not require this registration to use a ledger.

## Questions

For general privacy questions, use the [Edensplit issue tracker](https://github.com/MatthewLones/Tabfold/issues). Issues are public. Never post personal details, ledger entries, screenshots, device identifiers, access keys or invitation codes. For a private request, contact the person who shared the group or registration link directly.
