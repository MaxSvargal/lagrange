## 1. Tenant reads

- [x] 1.1 `PeriodStanding.of/2`, `Images.choices/1` and `Images.settings/1` take a loaded tenant or an id. Verify: a test counts one tenant read for each call given an id and none given a tenant.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/period_standing.ex and packages/lagrange_model_access/lib/lagrange/model_access/images.ex -- the base files, which read the tenant again from a struct
  Caught-by: packages/lagrange_billing/test/lagrange/billing/period_standing_reads_test.exs and packages/lagrange_model_access/test/lagrange/model_access/images/tenant_reads_test.exs -- both red on the base
  Verified: 2026-11-28, each test counts the `tenants` reads: 1 given an id, 0 given the loaded tenant, with the same result; both pass after the fix and fail on the base files. Callers (`Billing.period_standing`, `CreditPacks`, `Subscriptions`, `Images.Batch`) pass ids and are unchanged. Axonn passes its tenant after its next pin.

## 2. Journey sessions

- [ ] 2.1 The runner monitors each allowed LiveView and waits for `:DOWN` after `close_sessions()`. Verify: a two-act journey whose first act's LiveView sleeps 200 ms in `terminate/2` passes 20 times under `GATEHOUSE_REPEAT_UNTIL_FAILURE=20`.

## 3. Seeds compile once

- [ ] 3.1 `product_repeat` compiles before its seeds and runs them with `--no-compile`. Verify: three seeds of a product with colocated hooks run side by side 10 times with no `File.Error`.

## 4. The overload rerun hang

- [ ] 4.1 The rerun logs each phase before its first lane, and its quiet watchdog is 10 minutes. Verify: a test rerun held at the lock logs "waiting for" with the lock's name and is stopped after the shorter watchdog.
- [ ] 4.2 {no-behavior: measurement} Read the next hung rerun's log, name the wait in design.md, and add its fix as a task.

## 5. Docker floor in unit tests

- [ ] 5.1 `DockerDisk` takes a free-space reader; heavy run and rehearse tests pass one. Verify: those tests pass with the VM's free space under the floor.
