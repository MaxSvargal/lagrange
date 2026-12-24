## 1. Pacing

- [ ] 1.1 Write `platform/FR-303/S2` first in `packages/lagrange_kernel/test/lagrange/integrations/pace_test.exs` with four concurrent tasks; then add `pace_at` and `rate_per_minute` with the migration and `Lagrange.Integrations.Pace.take/1` as one `UPDATE ... RETURNING` (D1). Verify S2. Oracle: a `take/1` that reads `pace_at` and writes it in two statements hands two tasks the same slot and fails S2. {tokens: 30000}
- [ ] 1.2 Write `platform/FR-303/S1` and `S3` first in `pace_test.exs` on a test clock; then take a slot in `Delivery.attempt/1` before the claim, snooze on `{:wait, ms}`, add `set_rate` and the optional `Provider.rate_limit/0` (D2, D3). Verify both scenarios. Oracle: taking the slot after the claim counts the snoozed attempt and S1's messages end at attempt counts above 1; reading the provider's rate before the owner's ignores S3's 6 per minute. {tokens: 35000} {tier: standard}

## 2. Slow down

- [ ] 2.1 Write `platform/FR-304/S1` and `S2` first in `test/lagrange/integrations/throttle_test.exs`; then add `throttled_until`, the internal `throttle` action, `Failure.throttled?` and the `throttle_pause` config, and make `Delivery` throttle instead of failing (D4). Verify both scenarios. Oracle: calling `record_failure` on a throttled answer raises the S1 connection's failure count; a `throttle` that overwrites a later `throttled_until` with an earlier one lets S2's second message out early. {tokens: 30000} {tier: standard}
- [ ] 2.2 Write `platform/FR-305/S1` first in `test/lagrange/integrations/pace_product_test.exs` with a Bypass server and a fixture provider; then map 429 in `Lagrange.Http` to `kind: :throttled` with `retry_after` from `Retry-After` (seconds or HTTP date), and map it to `Failure{throttled?: true}` in `Context.request/3`; emit `[:lagrange, :integrations, :paced]` (D4, D5). Verify S1 and the existing `Lagrange.Http`, webhook and identity-mail tests. Oracle: a parser that reads only seconds treats an HTTP-date `Retry-After` as nil and waits the 60 s default in a variant of S1, which the test asserts against. {tokens: 30000} {tier: standard}

## 3. Docs

- [ ] 3.1 Extend `packages/lagrange_kernel/usage-rules/integrations.md` with `rate_limit/0`, `set_rate`, the throttled answer and what waits; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 8000} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate pace-calls-per-connection --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
