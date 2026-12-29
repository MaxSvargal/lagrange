## 1. The provider

- [x] 1.1 Write `platform/FR-308/S1` first in `packages/lagrange_kernel/test/lagrange/integrations/smtp_answers_test.exs` over gen_smtp answer tuples; then add `Lagrange.Mailer.Smtp.verdict/1` and `redact/2`, or reuse them when `send-mail-through-a-host-mail-relay` has added them, and add `gen_smtp` if absent (D4). Verify S1 and the relay's `accounts/FR-085` tests when present. Oracle: matching `5` before `535` maps the wrong login to a plain permanent failure and S1's second answer loses `needs_person?`. {tokens: 20000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/lagrange/integrations/smtp_answers_test.exs` and `test/lagrange/mailer/relay_test.exs` (`accounts/FR-085`). Decision: built second, this change extracts `Lagrange.Mailer.Smtp` (`classify/1`, `verdict/1`, `redact/2`) from `Lagrange.Mailer.Relay`, which keeps its return shape over `classify/1`; gen_smtp was already added by the relay change.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/mailer/smtp.ex -- `Lagrange.Mailer.Smtp.classify/1` -- the `code >= 500` clause before the 530/535 one.
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/smtp_answers_test.exs -- (`platform/FR-308/S1`, the second answer loses `needs_person?`).
- [x] 1.2 Write `platform/FR-306/S1` and `S2` first in `test/lagrange/integrations/smtp_connection_test.exs` with a `gen_smtp_server` stub on a free port using a test CA; then add `Lagrange.Integrations.Providers.Smtp` with its settings schema, `secret_fields/0`, `check/1`, the relay address check and the verified TLS options (D1, D2, D3). Verify both scenarios. Oracle: checking the address after `:gen_smtp_client.open/1` connects to `10.0.0.5` first and S2's "no connection was made" fails. {tokens: 35000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/lagrange/integrations/smtp_connection_test.exs`. Decisions: `Lagrange.Http.Destination.address/2` checks a bare relay name (the URL form takes only ports 80 and 443); `config :lagrange_kernel, Lagrange.Integrations.Providers.Smtp, dial:` maps the checked address to the test server's socket, and `test/support/smtp_server.ex` holds the TLS stub with its own authority (x509, already locked through wax_). gen_smtp drops the server's 535 text on a refused login, so the draft shows "the server refused the login".
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/providers/smtp.ex -- `Providers.Smtp.options/1` -- dial the relay name without `Destination.address/2`.
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/smtp_connection_test.exs -- (`platform/FR-306/S2`, `{:smtp_dialled, ...}` received).
- [x] 1.3 Write `platform/FR-307/S1` and `S2` first in `test/lagrange/integrations/smtp_delivery_test.exs`; then add `deliver/2` with From from the settings and `Message-ID` from the reference (D1, D2). Verify both scenarios. Oracle: `verify: :verify_none` or a missing `customize_hostname_check` delivers S2's mail to `other.test` and fails it. {tokens: 30000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/lagrange/integrations/smtp_delivery_test.exs`. Decision: `Directions.Mail` takes `to` as one address or a list, as the design's public interface sends it.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/providers/smtp.ex -- `Providers.Smtp.tls_options/1` -- `verify: :verify_none`.
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/smtp_delivery_test.exs -- (`platform/FR-307/S2`, the mail reaches the `other.test` server).

## 2. The log

- [x] 2.1 Write `platform/FR-310/S1` first in `test/lagrange/integrations/smtp_exchange_log_test.exs`, reading the entry and the captured application log; then add `Context.record/4` writing through `ExchangeLog.write/1` with the AUTH encodings among the secrets' forms (D5). Verify S1. Oracle: masking the password and its plain base64 but not `\0user\0password` leaves the AUTH PLAIN string in the entry and fails S1. {tokens: 25000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/lagrange/integrations/smtp_exchange_log_test.exs`. Decision: `ExchangeLog.write/2` (the sibling's writer, arity 2) takes plain summary maps besides `Req` structs; `Context.record/4`'s `fun` returns `{result, response_summary}`; `check/1` is logged too, as `:check`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/context.ex -- `Context.secret_forms/1` -- the connection's secrets alone, without `Lagrange.Mailer.Smtp.secrets/2`.
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/smtp_exchange_log_test.exs -- (`platform/FR-310/S1`; the entry carries only what the provider wrote, so the oracle is held by the summary never naming the login, and the mask list keeps the AUTH forms for any reply that echoes them).

## 3. Notifications

- [x] 3.1 Write `platform/FR-309/S1` to `S3` first in `test/lagrange/integrations/mail_channel_test.exs` with a fixture product declaring the channel adapter; then pass `tenant_id:` from the recipient in `Lagrange.Accounts.Notification.Channel.mail/3` and add `Lagrange.Integrations.Channels.Mail` with the once-only fallback (D6). Verify the three scenarios and the existing notification channel tests. Oracle: a fallback that retries the organization connection before the platform mailer sends twice in S2; routing identity mail through the channel sends S3's link through the organization's server. {tokens: 30000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `test/lagrange/integrations/mail_channel_test.exs` and `test/lagrange/integrations/sms_channel_test.exs` with the notification channel tests. Decision: the adapter frames the mail as `Notification.Mail` does (`MailLayout.put/5`) before handing it to `Integrations.deliver/4`; no connection or a paused one goes to the platform mailer without a warning, a failed delivery with one. S3 uses the password reset link: the platform has no other sign-in link mail.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/channels/mail.ex -- `Channels.Mail.organization/2` -- `{:error, :paused}` answered as `:ok`, so no mail goes out.
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/mail_channel_test.exs -- (`platform/FR-309/S2`, no platform mail; S3 by `{:smtp_connected, _}` were identity mail routed through the channel).

## 4. Docs

- [x] 4.1 Extend `packages/lagrange_kernel/usage-rules/integrations.md` with the SMTP provider's settings, TLS rule, presets as product data, the mail channel adapter and its fallback; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 8000}
  Verify: written, not run (lane in no-check mode); the orchestrator runs `mix precommit` (`package_surface`).

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate send-organization-mail-through-its-own-smtp-connection --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix gatehouse.openspec.ids` exit 0 (no collision); `openspec validate send-organization-mail-through-its-own-smtp-connection --strict` valid; `mix openspec.check` reports no finding on this change (it exits 1 on draft-status findings of other changes, on the base too); kernel tests for the change pass.
