## 1. Hard limit (`metering/FR-036`)

- [x] 1.1 Write `metering/FR-036/S2` and `S4` first in the product suite, S4 red on the base. Then key `hard_limit?` on whether the live subscription's plan prices overage in its currency instead of `Plans.paid?/1`. Oracle: keying on `paid?` keeps S4 red. {tokens: 20000}
  Verify: Axonn `mix test test/promoted/hold_a_run_to_its_budget test/promoted/sell_credit_packs test/promoted/own_subscriptions_through_payments` passes, S4 red on the base.
  Fault-injection: `hard_limit?` keyed on `Plans.paid?/1`
  Caught-by: metering/FR-036/S4

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
