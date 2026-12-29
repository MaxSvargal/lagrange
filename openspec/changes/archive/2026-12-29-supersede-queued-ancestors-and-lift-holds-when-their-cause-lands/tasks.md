## 1. Supersede and lift (`coding-loop/FR-953`, `coding-loop/FR-954`)

- [x] 1.1 Write `coding-loop/FR-953/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_supersede_test.exs` (`async: true`, a fixture repository with three branches and a temporary store); S1 and S2 are red on the base, where `enqueue/3` reads no other entry. Then supersede ancestors in `Gatehouse.OpenSpec.Land.enqueue/3` and drop merged entries before a train forms (design D1). Verify S1 to S3 and `land_test.exs`. Fault-injection: supersede entries of the same change instead of ancestors; S3 must supersede both and fail. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- supersede entries of the same change instead of ancestors in `enqueue/3`; the sibling is superseded too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_supersede_test.exs -- coding-loop/FR-953/S3 (1 of 3 failed with the fault, 13 of 13 pass without it)
- [x] 1.2 After 1.1, write `coding-loop/FR-954/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_hold_cause_test.exs`; then record a hold's cause as a ref or text and lift ref holds after each landing (design D2). Verify S1, S2 and the 1.1 file. Fault-injection: requeue a lifted entry at the time of the lift; S1 must see it behind newer entries and fail. {tokens: 25000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex -- requeue a lifted entry at the time of the lift (remove and put) instead of keeping its file
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_hold_cause_test.exs -- coding-loop/FR-954/S1 (order lane/a, lane/c, lane/b instead of lane/a, lane/b, lane/c; 20 of 20 pass without the fault)
- [x] 1.3 After 1.2, write `coding-loop/FR-954/S3` first in `packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs`, red on the base, where the new loop holds task 2.1 on the old loop's waiting run and the next watch tick withdraws that run as superseded. Then `Lagrange.Loop.Inbox.withdraw_superseded/1` is the one `coding-loop/FR-1946` withdrawal, and the runner calls it before it reads the waiting runs it holds on. {tokens: 15000} {subject: Lift a hold on a run the loop supersedes}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs` green, S3 red on the base.
  Hand case (owner 2026-12-13): loop 3f6ab2b9 of RESHER 151 held task 4.1 on run 24b785c7, then the watch withdrew that run as superseded by the same loop, and the loop ended with no work.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:793 -- `hold_parked/3` without `Inbox.withdraw_superseded/1` (run on the base, exit 2, 3 of 4)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs:84 -- the new loop recorded a `held` event on the run it supersedes

## 2. Measure

- [x] 2.1 {no-behavior: measurement} After 1.2 is on main and the lander runs trains, count over three days the `superseded`, `merged` and `unheld` records by author, beside design.md, Evidence, with `MEASURED <date>` in `docs/agents/measurements.md`. Verify no hand supersede of a `descendant` or `merged` entry (proposal.md, Metric). {tokens: 8000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate supersede-queued-ancestors-and-lift-holds-when-their-cause-lands --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
