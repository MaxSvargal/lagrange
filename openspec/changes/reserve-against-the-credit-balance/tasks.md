## 1. Contract

- [ ] 1.1 Write `contract/credit_reservation_test.exs`, `contract/credit_settlement_test.exs`, `contract/step_credits_test.exs`, `contract/prepaid_stop_test.exs` and `contract/covered_consumption_test.exs`, one test per scenario in `contract.yaml`, tagged `@describetag scenario:`. Verify: `mix openspec.ash.verify reserve-against-the-credit-balance` reports remaining work, not `ungradeable`. Oracle: the verify run's report.

## 2. The prepaid stop

- [ ] 2.1 Read the overage price in `PeriodStanding`, and read a missing included row as zero. Fix `metering/FR-036/S2`'s fixture to name a price. Verify: `metering/FR-036/S1`-`S4`. Oracle: the standing's `hard_limit?` and a refused model call.
- [ ] 2.2 Add the boot warning for a paid plan with no price and no row. Verify: `metering/FR-036/S5`. Oracle: the boot results.

## 3. The reservation

- [ ] 3.1 Add `CreditReservation`, its migration, its identity on tenant and key, and narrow the advisory lock to the tenant. Verify: `mix openspec.ash.verify` grades the resource lines, and a migration test rolls back and forward. Oracle: the verify report.
- [ ] 3.2 Implement the hold in the order, all or nothing, with the shortfall and the repeated key. Verify: `billing/FR-032/S1`-`S4`, with S1 run from concurrent tasks against the database. Oracle: `credits_left` per grant and the refusal's shortfall.
- [ ] 3.3 Implement settling by part and the cap. Verify: `billing/FR-033/S1`, `S4`. Oracle: `settled_credits` and the operator event.
- [ ] 3.4 Implement close, the return order and the returned grant, and let refund follow `returned_from_id`. Verify: `billing/FR-033/S2`, `S3`, and `billing/FR-025`'s scenarios still pass with a new case on a returned grant. Oracle: each grant's `credits_left` and `expires_at`.
- [ ] 3.5 Add the sweep on `:run_reconcile` that releases an open reservation past its hold, and refuse a late charge. Verify: `billing/FR-033/S5`. Oracle: the balance and the operator event.

## 4. The ledger

- [ ] 4.1 Add `credit_reservation_id` to `ConsumptionRecord`, and exclude marked rows from `used`. Add settled allowance to `used`, and include `allowance_held` in the draw's reading. Verify: `metering/FR-039/S1`, `billing/FR-023/S3`. Oracle: `standing_totals` and the grant's `credits_left`.
- [ ] 4.2 Report held credits on standing. Verify: `metering/FR-039/S2`. Oracle: the standing's fields.
- [ ] 4.3 Mark a provider call's consumption with the reservation its stage holds. Verify: a test runs a stage with credits and a model call, and reads the record's `credit_reservation_id`. Oracle: the row.

## 5. The engine

- [ ] 5.1 Add the three optional callbacks to `Engine.Meter`, implement them in `Platform.Ports.Meter` and `Meter.Fake`. Verify: the fake and the real port pass one shared test module. Oracle: the shared cases.
- [ ] 5.2 Add the optional `credits/2` step callback, and reserve, park, settle and close around the body in `Flow.Runner`. Verify: `engine/FR-549/S1`, `S2`, `S3`, `S5`. Oracle: the fake meter's state and the fake provider's job count.
- [ ] 5.3 Lift a `credit_balance` park through `BudgetLiftWorker` on a purchase. Verify: `engine/FR-549/S4`, and `billing/FR-023/S2` still passes. Oracle: the recorded lift's reason and the run's state.

## 6. Docs and gate

- [ ] 6.1 Document the reservation, the step callback and the breaking stop in the package's `usage-rules/` and upgrade notes. Verify: `mix gatehouse.api` lists the new public functions. Oracle: the task's output.
- [ ] 6.2 Run `mix precommit` and `mix openspec.ash.verify reserve-against-the-credit-balance`. Verify: both exit 0. Oracle: the exit codes.
