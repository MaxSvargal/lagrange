## 1. The declaration

- [x] 1.1 Write `accounts/FR-094/S1` first in `packages/lagrange_kernel/test/lagrange/product/default_channels_test.exs` with a fixture product; red while `default:` is boolean. Then widen the `@subject` schema type, add `default_channels` to `Lagrange.Product.Subject`, the normalizing transformer, the verifier, and `Declaration.default_channels/1` (D1). Verify S1 and `test/lagrange/product/*_test.exs`. Oracle: a verifier that checks only `Declaration.channel_names/0` at runtime lets the fixture compile and fails S1. {tokens: 30000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/product/*_test.exs test/lagrange/accounts/notification*_test.exs` (145 green; S1 red with "expected boolean, got: [:pager]" before the change). The verifier runs inside `Transformers.Check`, so the error carries the declaring file like the other declaration checks.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/transformers/check.ex -- `Verifiers.DefaultChannels` left out of the compile-time checks, so only the runtime channel list could catch `:fax`
  Caught-by: packages/lagrange_kernel/test/lagrange/product/default_channels_test.exs:54 -- "a default channel the release does not declare fails the compile"

## 2. Read-time defaults

- [x] 2.1 Write `accounts/FR-092/S1` to `S4` and `accounts/FR-094/S2` first in `packages/lagrange_kernel/test/lagrange/accounts/notification_defaults_test.exs` with a fixture channel adapter `:pager`; then add `NotificationPreference.declined_on` and make `by_default/4` and `channels/4` read the default per channel (D2). Verify the five scenarios and `test/lagrange/accounts/notification*_test.exs`. Oracle: a `channels/4` that applies the default only when the person has no answer on any channel loses `:pager` in S2 and fails it; a `by_default/4` that still reads `declined_email_for` drops the S2 member from recipients. {tokens: 45000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/notification*_test.exs` and every test naming `Notification.channels`, `recipients`, `notify` or `Channel.deliver` (44 green; four of the five scenarios red before the change). S4 reads `recipients/3` and `channels/4` for `:payment_due`, since the fixture product declares no sender for it. A default channel the release cannot deliver on goes by email, as an answered one did.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification.ex -- `channels/4` applies the default only when the person has no answer on any channel
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/notification_defaults_test.exs:128 -- "an answer off on email decides email only"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification.ex -- `by_default/4` drops a member who turned off any default channel, as reading `declined_email_for` did
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/notification_defaults_test.exs:128 -- "an answer off on email decides email only"

## 3. Unavailable for one organization

- [x] 3.1 Write `accounts/FR-093/S1` and `S2` first in `test/lagrange/accounts/notification_available_for_test.exs`; then add the optional `available_for?/1` callback, `Declaration.available_for?/2` and the fallback in `channels/4`, treating a raise as `false` (D3). Verify both scenarios. Oracle: dropping the channel instead of mapping it to `{:email, nil}` loses the notification and fails S1. {tokens: 25000}
  Verify: `cd packages/lagrange_kernel && mix test test/lagrange/accounts/notification_available_for_test.exs test/lagrange/accounts/notification_defaults_test.exs` (S1, S2 and the raise case green; S1 red before the change), and `test/lagrange/accounts/` green but for `placement_test.exs`, which the inbox's tenant-owned `InboxEntry` fails, fixed with that change's gates. Each fallback emits `[:lagrange, :notification, :fallback]` with subject, channel and reason `:unavailable` or `:unlinked`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/notification.ex -- a channel the organization cannot use is dropped instead of going by email
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/notification_available_for_test.exs:110 -- "an organization without the provider gets the notification by email once"

## 4. Docs

- [x] 4.1 Extend `packages/lagrange_kernel/usage-rules/product.md` and `usage-rules/accounts.md` with "Default channels": the `default:` forms, the read-time rule, `available_for?/1` for adapters, what the product writes versus gets; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 8000}
  Verify: `mix gatehouse.surface` exits 0 ("packages/lagrange_kernel within its baseline"); its reported items are the kernel's existing unused exports and env reads, none new from this change.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate declare-default-channels-per-subject --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix precommit` green on base 4c1f39507 (GATEHOUSE_BASE=origin/main), tree f78692fdefb3; `mix gatehouse.openspec.ids` 0 collisions; `mix openspec.check` exit 0; `openspec validate declare-default-channels-per-subject --strict` valid.
