## 1. The submission gate

- [x] 1.1 Write `sandbox/FR-1565/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/mail/gate_test.exs`, sending through `gen_smtp_client` to the gate on a test port with the relay adapter replaced by a `Req.Test`-style stub; red today. Then add `Lagrange.Hosting.Mail.Gate` (gen_smtp server, design D1), `Lagrange.Hosting.Mail.Outcome` (resource and migration in `packages/lagrange_hosting/priv/repo/migrations/`), one gate login in `packages/lagrange_host/roles/mail/`, and the SMTP_* and MAIL_* names in `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex`. Verify the file passes. {tokens: 45000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/mail.ex -- authenticate/2 accepted any password for a known project instead of comparing it with the project's login
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/mail/gate_test.exs:35 -- "another project's login is refused and nothing reaches the relay"
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/mail/submission.ex -- record/4 forwarded the message and wrote no outcome row
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/mail/gate_test.exs:17 -- "a message reaches the relay once and is recorded without an address"

## 2. Held mail

- [x] 2.1 Write `sandbox/FR-1566/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/mail/hold_test.exs`, with the month read from `Lagrange.Engine.Clock` frozen by `LagrangeTestKit.Clock`; red today. Then count per project and month, hold over the cap, release on the month's turn or a raised cap, and expire after 7 days (design D2) in `packages/lagrange_hosting/lib/lagrange/hosting/mail/release.ex` (Oban job). Verify the file passes. {after: 1.1} {tokens: 40000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/mail/submission.ex -- over the cap answered a 552-style refusal instead of holding
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/mail/hold_test.exs:39 -- "the message over the cap is held and the application's send succeeds"
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/mail/release.ex -- held mail left newest first
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/mail/hold_test.exs:49 -- "held mail leaves oldest first when the month turns"

## 3. The sender

- [x] 3.1 Write `sandbox/FR-1567/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/mail/sender_test.exs` with a fixture extension; red today. Then add the optional `mail_sender/1` callback to `packages/lagrange_hosting/lib/lagrange/hosting/extension.ex` and the `From` rewrite in the gate (design D5). Verify the file passes. {after: 1.1} {tokens: 20000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/mail/sender.ex -- rewrite/2 kept the application's `From` as written
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/mail/sender_test.exs:34 -- "a foreign From is replaced and the message is sent"

## 4. The items and the SMS stub

- [x] 4.1 Write `platform/FR-344/S1` to `S3` first in `packages/lagrange_hosting/test/lagrange/hosting/sms_test.exs` and `packages/lagrange_hosting/test/lagrange/hosting/items_test.exs`; red today. Then add `packages/lagrange_hosting/priv/items/mail/item.yaml`, `packages/lagrange_hosting/priv/items/sms/item.yaml`, the `SMS_URL` and `SMS_TOKEN` names, and `Lagrange.Hosting.Sms` (design D4). Verify both files pass. {tokens: 35000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/sms.ex -- an empty phone skipped validation
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/sms_test.exs:52 -- "an empty phone is refused with the direction's reason"
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/sms.ex -- an unconnected text was recorded as sent
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/sms_test.exs:39 -- "a text with no provider is recorded only"

## 5. Docs and gates

- [ ] 5.1 Name the items, the names and `mail_sender/1` in `packages/lagrange_hosting/usage-rules.md` and `packages/lagrange_hosting/README.md`. Verify `openspec validate give-applications-mail-and-an-sms-stub --strict` exits 0. {no-behavior: documentation} {tokens: 8000}
- [ ] 5.2 Run the lane gate and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tokens: 5000}
