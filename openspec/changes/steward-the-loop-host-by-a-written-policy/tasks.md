## 1. Policy and identity

- [ ] 1.1 Write `coding-loop/FR-365/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_policy_test.exs` with fixture policy files, a recorded verb runner and a temp decision log; S1 is red on the base, where no steward exists. Then add the policy reader, the runner check of design D1 and D2 and the audit rows of D7. Verify S1 to S3. Oracle: checking the policy after the verb runs fails S2; treating a parse error as an empty allow list that falls through to defaults fails S3.
- [ ] 1.2 After 1.1, write `coding-loop/FR-366/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_identity_test.exs`, and `coding-loop/FR-366/S2` in `packages/lagrange_host/test/loop_host_steward_test.exs` over the rendered role; S1 is red on the base. Then add the author check and the `Acted-By: steward` mark. Verify both. Oracle: checking only the last commit's mark lets a lane with one steward commit land in S1.
- [ ] 1.3 After 1.2, add the `lagrange-steward` account, sudoers lines and unit to the `loop_host` role (design D3), with no production key. Verify the role's Molecule scenario and `mix host.converge --check` on staging. {no-behavior: role configuration graded by its scenario}

## 2. Budget, kill switch, digest

- [ ] 2.1 After 1.1, write `coding-loop/FR-367/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_budget_test.exs` with an injected clock and spend; S1 is red on the base. Then add the caps, timeout, thrash stop and `pause --steward` of design D5 and D6. Verify S1 to S3. Oracle: reading the pause only at start misses S2's second action; counting thrash across triggers stops unrelated work in S3's control case.
- [ ] 2.2 After 2.1, write `coding-loop/FR-368/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_digest_test.exs`; S1 is red on the base. Then add the deny list of design D4 and the digest of D8. Verify S1 and S2. Oracle: a deny list read from the policy lets S1 approve; a digest keyed per event makes five items in S2.

## 3. Metrics and shadow run

- [ ] 3.1 After 2.2, write `coding-loop/FR-369/S1` first in `packages/lagrange_loop/test/lagrange/loop/metrics_steward_test.exs` beside the `coding-loop/FR-275` tests; S1 is red on the base. Then add the three figures of design D9. Verify S1 and the FR-275 scenarios. Oracle: counting idle minutes while a rerun is queued gives more than 40 in S1.
- [ ] 3.2 After 3.1, run the steward in shadow on staging for seven days and record under this task the actions it would have taken, the escalations and the untouched share, `MEASURED <date>`. {no-behavior: a measurement}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate steward-the-loop-host-by-a-written-policy --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}

## 5. Amendment 2026-11-14: wakes

- [ ] 5.1 After 2.2, write `coding-loop/FR-439/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/chain_waiter_test.exs` with a stubbed verdict stream, rule table and policy; S1 is red on the base, where no waiter exists. Then add the chain waiter of design D10. Verify S1 to S4. Oracle: a waiter that wakes on every green batch makes three wakes in S1; one per batch makes two waiters in S4.
- [ ] 5.2 After 3.1, write `coding-loop/FR-369/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/metrics_wakes_test.exs` beside the other `coding-loop/FR-275` tests; S2 is red on the base. Then add the wake figures and the weekly item of design D11. Verify S2, S3 and the FR-275 scenarios. Oracle: counting every turn as a wake gives 4 in S2; comparing against the best earlier week instead of the week before fails S3.
- [ ] 5.3 {no-behavior: measurement} After 5.2 has run for seven days, record the first week's wakes per day and tokens per wake as `MEASURED <date>` in `docs/agents/measurements.md` and here, and set the first floor in the policy from it.
