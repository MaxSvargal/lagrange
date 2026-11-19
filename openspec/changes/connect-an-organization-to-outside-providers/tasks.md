## 1. Declaration and behaviours

- [x] 1.1 Write `platform/FR-295/S2` and `platform/FR-289/S2` first in `packages/lagrange_kernel/test/lagrange/integrations/declaration_test.exs` with fixture products; then add the `integrations` section (`direction`, `provider`), the kernel `:sms` and `:mail` directions, the behaviour verifier, `Declaration.providers/1` with stubs dropped in `:prod`, and the `Provider`, `Direction`, `Context` (with `reference`), `Sent`, `Receipt` and `Failure` modules (D1, D4). Verify both scenarios. Oracle: a stub filter applied only when listing, not on delivery, lets the S2 delivery through and fails it. {tokens: 45000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/declaration_test.exs` (4 tests, FR-289/S2 and FR-295/S2 green).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- `adapter/1` resolved a stub without asking `Declaration.offered?/1` (the filter kept only on listing)
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/declaration_test.exs:54 -- "a stub is listed and usable in development and test, and neither in production"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/verifiers/integrations.ex -- the callback check never reported a missing callback
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/declaration_test.exs:68 -- "an adapter without deliver/2 fails the product's compile, naming the provider"
- [x] 1.2 Write `platform/FR-294/S1` first in `test/lagrange/integrations/sms_segments_test.exs`; then add `Directions.Sms.segments/1` (D7). Verify S1. Oracle: counting bytes instead of UTF-16 units miscounts the Cyrillic case and fails S1; counting `€` as one septet keeps 80+1 at 1 but the 160-character variant with one `€` (added to the test) at 1 instead of 2. {tokens: 15000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/sms_segments_test.exs` (3 tests, FR-294/S1 green).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/directions/sms.ex -- UCS-2 length counted in bytes instead of UTF-16 code units
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/sms_segments_test.exs:9 -- "GSM and UCS-2 boundaries" (and :28)
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/directions/sms.ex -- an extension character (`€`) counted as one septet
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/sms_segments_test.exs:20 -- "an extension character counts two, so 159 characters and one € take two parts"

## 2. Connections

- [x] 2.1 Write `platform/FR-289/S1`, `platform/FR-290/S1` and `S2`, and `platform/FR-292/S1` and `S2` first in `test/lagrange/integrations/connection_test.exs`; then add `Lagrange.Integrations.Connection` with tenant by attribute, the state machine, the check-running change, the draft-on-change rule, `credentials` as a declared secret, `ProductAllows` policies and the migration (D2). Verify the five scenarios. Oracle: an `activate` that sets the state before running the check leaves the S1 connection active and fails it; credentials not declared secret appear in the S2 read of `FR-292`. {tokens: 60000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/connection_test.exs` (5 tests: FR-289/S1, FR-290/S1 and S2, FR-292/S1 and S2 green). `Lagrange.Integrations.deliver/4` resolves and refuses connections here, since FR-290/S1 and FR-292/S1 need it; 3.1 adds the failure run, the pause and the exchange log.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/connection.ex -- `activate` without the check-running change, so the state is set and no check runs
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/connection_test.exs:79 -- "a failing check keeps the connection a draft, names the answer, and nothing is sent through it"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/connection.ex -- `credentials` not declared secret
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/connection_test.exs:135 -- "the creator reads the settings and never the credentials"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- `deliver/4` reads the named connection without the caller's tenant
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/connection_test.exs:118 -- "another organization's delivery naming the connection is refused as if it did not exist"
- [x] 2.2 Write `platform/FR-291/S1` and `S2` first in `test/lagrange/integrations/default_connection_test.exs`; then add the partial identity and `make_default` (D3). Verify both scenarios. Oracle: an identity without the `state = 'active'` clause refuses a second default after the first is archived; a `make_default` that clears the old default after the insert violates the identity and fails S1. {tokens: 25000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/default_connection_test.exs` (3 tests: FR-291/S1 twice, FR-291/S2 green). `make_default` clears the previous default in any state, so a paused default replaced while paused resumes as not the default; `archive` already clears the flag, so the identity's state clause matters for a paused former default rather than an archived one.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/changes/make_default.ex -- the previous default cleared after the update instead of before it
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/default_connection_test.exs:65 -- "a new default replaces the old, and the next delivery goes through it"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- the default lookup of `deliver/4` ignores the connection's state
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/default_connection_test.exs:78 -- "with no active connection for the direction, a delivery is refused and nothing is sent"

## 3. Delivering and pausing

- [x] 3.1 Write `platform/FR-292/S3`, `platform/FR-293/S1` to `S3` and `platform/FR-295/S1` first in `test/lagrange/integrations/deliver_test.exs` with a stub provider and a fixture product; then add `Lagrange.Integrations.deliver/4`, `Context.request/3`, `record_success`, `record_failure` with the limit and the pause effect through `Notify`, and the platform subject `integration_failing` with its sender (D4, D5). Verify the five scenarios. Oracle: a non-atomic failure count lets two concurrent failures count once; a pause notification sent outside the effect is sent twice when the fourth delivery is also counted, failing `FR-293/S1`'s "once". {tokens: 60000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/deliver_test.exs` (5 green, 0/5 before the change) and `test/lagrange/integrations test/lagrange/accounts test/lagrange/product` (497 green). The limit reads `config :lagrange_kernel, Lagrange.Integrations, failure_limit:` (5 by default). FR-293/S1 delivers by `connection:`, since a paused connection is no longer the default and a delivery naming none answers `:no_connection` (FR-291/S2). `:integration_failing` is a platform subject with its sender `Lagrange.Integrations.Senders.IntegrationFailing`; the pause tells members through the `:pause_failing` effect, after the pause commits.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- the pause waits for one failure past the limit (`>` instead of `>=`)
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/deliver_test.exs:134 -- "the limit pauses the connection, the next delivery is refused, and members are told once"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations.ex -- a success leaves the count of failures in a row as it was
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/deliver_test.exs:171 -- "a success resets the count"
- [x] 3.2 Add `Lagrange.Integrations.Channels.Sms` with `deliver/3` through D5 and `available_for?/1` (D6); test it in `test/lagrange/integrations/sms_channel_test.exs` against `accounts/FR-093`'s fallback. Verify the test. Oracle: an `available_for?/1` that ignores the state answers yes for a paused connection, sends nothing and loses the notification. {tokens: 25000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/integrations/sms_channel_test.exs` (4 green: texted through an active default, by email once when paused or absent, a long title cut to one part). `available_for?/1` reads `Lagrange.Integrations.deliverable?/2`, the default lookup `deliver/4` uses, on the partial unique index of active defaults. The person's phone is their enabled `:sms` messenger link. The text is the rendered title cut to `config :lagrange_kernel, Lagrange.Integrations, sms_parts:` (1 by default). A failure that may pass later is held by `{:retry_after, seconds}`; any other is logged and counted on the connection.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/integrations/channels/sms.ex -- `available_for?/1` answers yes for any SMS connection that is not archived, paused included
  Caught-by: packages/lagrange_kernel/test/lagrange/integrations/sms_channel_test.exs:127 -- "a paused SMS connection sends the notification by email once, and texts nothing"

## 4. Docs

- [x] 4.1 Write `packages/lagrange_kernel/usage-rules/integrations.md`: declaring `integrations do`, writing a provider adapter over `Context`, `Failure` flags and what they do, the SMS channel, what the product writes versus gets, extension points; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 12000}
  Verify: `mix gatehouse.surface` exits 0 ("packages/lagrange_kernel within its baseline"), no reported item from this change.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate connect-an-organization-to-outside-providers --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix precommit` green on base 4c1f39507 (GATEHOUSE_BASE=origin/main), tree f78692fdefb3; `mix gatehouse.openspec.ids` 0 collisions; `mix openspec.check` exit 0; `openspec validate connect-an-organization-to-outside-providers --strict` valid.
