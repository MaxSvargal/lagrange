## 1. Contract

- [ ] 1.1 Write `contract/credit_reservation_test.exs`, `contract/credit_settlement_test.exs`, `contract/step_credits_test.exs`, `contract/prepaid_stop_test.exs` and `contract/covered_consumption_test.exs`, one test per scenario in `contract.yaml`, tagged `@describetag scenario:`. Verify: `mix openspec.ash.verify reserve-against-the-credit-balance` reports remaining work, not `ungradeable`. Oracle: the verify run's report.

## 2. The prepaid stop

- [x] 2.1 Read the overage price in `PeriodStanding`, and read a missing included row as zero. Fix `metering/FR-036/S2`'s fixture to name a price. Verify: `metering/FR-036/S1`-`S4`. Oracle: the standing's `hard_limit?` and a refused model call.
  Verify: `contract/prepaid_stop_test.exs` S1, S2, S4 pass; the S2 fixture names an overage price.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/period_standing.ex -- changed `true -> 0` to `true -> nil` in unlisted_credits/3
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/prepaid_stop_test.exs -- "metering/FR-036/S5 -- a plan that can never stop is named at boot a paid plan with no row is named and its tenants read zero included"
- [x] 2.2 Add the boot warning for a paid plan with no price and no row. Verify: `metering/FR-036/S5`. Oracle: the boot results.
  Verify: `contract/prepaid_stop_test.exs` S5 passes.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/billing.ex -- negated `MapSet.member?` in unlisted_paid_plans_check/0
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/prepaid_stop_test.exs -- "metering/FR-036/S5 -- a plan that can never stop is named at boot a paid plan with no row is named and its tenants read zero included"

## 3. The reservation

- [x] 3.1 Add `CreditReservation`, its migration, its identity on tenant and key, and narrow the advisory lock to the tenant. Verify: `mix openspec.ash.verify` grades the resource lines, and a migration test rolls back and forward. Oracle: the verify report.
  Verify: the resource, migration and narrowed lock exist; the new contract files pass against the migrated database.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_reservations.ex -- took the grants before the allowance in hold/5
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/credit_reservation_test.exs -- "billing/FR-032/S2 -- a hold follows the order"
- [x] 3.2 Implement the hold in the order, all or nothing, with the shortfall and the repeated key. Verify: `billing/FR-032/S1`-`S4`, with S1 run from concurrent tasks against the database. Oracle: `credits_left` per grant and the refusal's shortfall.
  Verify: billing/FR-032/S1-S4 pass in contract/credit_reservation_test.exs.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_reservations.ex -- accepted a short take in take/3
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/credit_reservation_test.exs -- "billing/FR-032/S3 -- a short balance holds nothing"
- [x] 3.3 Implement settling by part and the cap. Verify: `billing/FR-033/S1`, `S4`. Oracle: `settled_credits` and the operator event.
  Verify: billing/FR-033/S1 and S4 pass in contract/credit_settlement_test.exs.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_reservations.ex -- removed the once-per-part clause of settle/5
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/credit_settlement_test.exs -- "billing/FR-033/S1 -- a part settles once"
- [x] 3.4 Implement close, the return order and the returned grant, and let refund follow `returned_from_id`. Verify: `billing/FR-033/S2`, `S3`, and `billing/FR-025`'s scenarios still pass with a new case on a returned grant. Oracle: each grant's `credits_left` and `expires_at`.
  Verify: billing/FR-033/S2, S3 and the FR-025 refund test pass.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_reservations.ex -- sorted the return sources earliest-expiring first
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/credit_settlement_test.exs -- "billing/FR-033/S2 -- closing returns the rest"
- [x] 3.5 Add the sweep on `:run_reconcile` that releases an open reservation past its hold, and refuse a late charge. Verify: `billing/FR-033/S5`. Oracle: the balance and the operator event.
  Verify: billing/FR-033/S5 passes.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_reservations.ex -- removed the give_back_credits! call in the return
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/credit_settlement_test.exs -- "billing/FR-033/S5 -- an abandoned reservation is released"

## 4. The ledger

- [x] 4.1 Add `credit_reservation_id` to `ConsumptionRecord`, and exclude marked rows from `used`. Add settled allowance to `used`, and include `allowance_held` in the draw's reading. Verify: `metering/FR-040/S1`, `billing/FR-023/S3`. Oracle: `standing_totals` and the grant's `credits_left`.
  Verify: metering/FR-040/S1 passes.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/metering/actions/period_totals.ex -- removed the is_nil(credit_reservation_id) filter
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/covered_consumption_test.exs -- "metering/FR-040/S1 -- a covered call counts once"
- [x] 4.2 Report held credits on standing. Verify: `metering/FR-040/S2`. Oracle: the standing's fields.
  Verify: metering/FR-040/S2 passes.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/period_standing.ex -- set held_credits to 0
  Caught-by: openspec/changes/reserve-against-the-credit-balance/contract/covered_consumption_test.exs -- "metering/FR-040/S2 -- standing shows what is held"
- [ ] 4.3 Mark a provider call's consumption with the reservation its stage holds. Verify: a test runs a stage with credits and a model call, and reads the record's `credit_reservation_id`. Oracle: the row.

## 5. The engine

- [ ] 5.1 Add the three optional callbacks to `Engine.Meter`, implement them in `Platform.Ports.Meter` and `Meter.Fake`. Verify: the fake and the real port pass one shared test module. Oracle: the shared cases.
- [ ] 5.2 Add the optional `credits/2` step callback, and reserve, park, settle and close around the body in `Flow.Runner`. Verify: `engine/FR-603/S1`, `S2`, `S3`, `S5`. Oracle: the fake meter's state and the fake provider's job count.
- [ ] 5.3 Lift a `credit_balance` park through `BudgetLiftWorker` on a purchase. Verify: `engine/FR-603/S4`, and `billing/FR-023/S2` still passes. Oracle: the recorded lift's reason and the run's state.

## 6. Docs and gate

- [ ] 6.1 Document the reservation, the step callback and the breaking stop in the package's `usage-rules/` and upgrade notes. Verify: `mix gatehouse.api` lists the new public functions. Oracle: the task's output.
- [ ] 6.2 Run `mix precommit` and `mix openspec.ash.verify reserve-against-the-credit-balance`. Verify: both exit 0. Oracle: the exit codes.
