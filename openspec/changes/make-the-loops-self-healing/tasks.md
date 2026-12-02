## 1. The checker outside the loop (`coding-loop/FR-1956`)

- [x] 1.1 Write `coding-loop/FR-1956/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/invariants_test.exs`, with a fake clock, a fake person channel and fake collector files. They are red on the base, which has no `Lagrange.Loop.Invariants`. Then the heartbeat in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`, the heartbeat check and the unread-alert route in `health_pass.ex` (design D1, D3).
  Verify: on 178 through `step:affected`, `packages/lagrange_loop/test/lagrange/loop/invariants_test.exs` and `packages/lagrange_host/test/loop_host_hourly_canary_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the unread check compares with the raise time, not the last inbox read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "an unread alert reaches the person channel"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the heartbeat age is not compared with the bound
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a stale heartbeat is a person alert"
  Lane note: written in no-check mode; the tests and gates above were not run in the lane, the orchestrator runs them.

## 2. Progress and leases (`coding-loop/FR-1957`)

- [x] 2.1 Write `coding-loop/FR-1957/S1` first in the same file, over a fake systemctl and a fake build runner. It is red on the base, where the collector writes no `NRestarts`. Then the collector's `systemctl show -p NRestarts,ActiveEnterTimestamp`, the progress check and the two-heal bound (design D2, I2).
  Verify: the same command as 1.1, on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the heal count is not kept per incident
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a crash loop the failed list cannot see is healed twice, then escalated"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- `NRestarts` is dropped from the show line
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a crash loop the failed list cannot see is healed twice, then escalated"
  Lane note: written in no-check mode; the tests and gates above were not run in the lane, the orchestrator runs them.

- [x] 2.2 Write `coding-loop/FR-1957/S2` first in the same file; red on the base, where a lock has no lease. Then the lease on locks, claims and seats, renewed by run events (design D2, I3).
  Verify: the same command as 1.1, and `packages/lagrange_loop/test/lagrange/loop/locks_test.exs` on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- an expired lease is released but the run stays `running`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a lock held by a run with no progress is released"
  Lane note: written in no-check mode, tests not run. The lease covers the loop locks; claims and check-host seats have no lease yet (see the hand-back).

## 3. One hold record (`coding-loop/FR-1958`)

- [x] 3.1 Write `coding-loop/FR-1958/S1` to `S3` first in the same file and in `packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs`; red on the base, where `Hold` has no `until` and `StreamCost` places a `stream:` hold. Then `until` and `check` on `Hold`, the lift and overdue checks, and the fix item in `stream_cost.ex` (design D4).
  Verify: the same command as 1.1, and `stream_cost_test.exs` on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex -- the `stream:` hold is still placed beside the fix item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "the park ratio opens a fix item, not a hold"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- an overdue person hold is lifted instead of asked
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a person hold past its deadline asks its owner"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the lift check's result is ignored
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "an environment-caused hold lifts when the environment is well"
  Lane note: written in no-check mode. Orchestrator decision 2026-12-03, option (a): park_ceiling opens the fix item `stream:park:<stream>` and places no hold; the cost ceiling still holds. S3 is a new test in `invariants_test.exs`; `stream_cost_test.exs` was left alone (test_integrity). The old assertions that expect the park hold need a person commit: `stream_cost_test.exs` FR-031/S2 ("held naming 0.4 and 0.3"), the FR-031/S1 resume test that parks 10 of 10, the "no converged task in the window" test's last line, and `stream_coder_parks_test.exs` FR-1944/S2. The approved text of `coding-loop/FR-031` (S2) and the delta of `coding-loop/FR-1944` still say the park ratio holds: an SCR aligns them. The holds snapshot `20261203120000.json` was written by hand without a hash: regenerate it with `mix ash.codegen`.

## 4. Main green (`coding-loop/FR-1959`)

- [x] 4.1 Write `coding-loop/FR-1959/S1` and `S2` first in the same file over a fake mirror with a green ref and a fake prove record; red on the base. Then the main-green check and the landing hold (design D2, I1).
  Verify: the same command as 1.1, on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- a running prove of an older tip counts as proving the current tip
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "an unproven main past its bound is an alert"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- a red prove opens the fix item but no landing hold
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a red main stops landings"
  Lane note: written in no-check mode, tests not run. The check takes the mirror's state as `:main` input; no reader of the green ref and prove record is wired into the health verb yet, and no landing path reads the `landing:<repo>` hold yet (see the hand-back).

## 5. Capacity, delivery, disk, asks and sessions (`coding-loop/FR-1960`)

- [x] 5.1 Write `coding-loop/FR-1960/S1` to `S3` first in the same file over a fake seat probe, a fake starter, fake inbox items and a fake session log; red on the base. Then checks I5 to I10 (design D2). They call the heals of the drafts the proposal names, or raise only the alert where a draft is not yet built.
  Verify: the same command as 1.1, and `packages/lagrange_loop/test/lagrange/loop/sessions_test.exs` on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- free seats are counted on 130, not on 178
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "free seats with runnable work start it"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the ask's own age is used instead of the time its loop ended
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "an ask whose run ended is closed"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- lane sessions are skipped because they have no slot
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a stopped lane session past its bound is an alert"
  Lane note: written in no-check mode, tests not run. I5 (idle start), I8 (orphan close, 4 h escalation), I9 (`session:stopped` over `Sessions.stopped/1`) and I10 (sweep under 12 %, two heals) are in `Invariants`; I6 is alert-only over an `:agents_builds` probe; I7 stays the existing `HealthPass.Delivery` check (2 h). The seat, slot, runnable, starter and agents-host probes are options: the health verb does not pass real ones yet (follow-up 8.1).

## 6. Drills and vitals (`coding-loop/FR-1961`)

- [ ] 6.1 Write `coding-loop/FR-1961/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/drill_test.exs` over a fake copy and fake events; red on the base, which has no `drill` or `vitals` verb. Then `drill.ex`, the copy guard, the fault list F1 to F15 of design D5, and the `vitals --week` verb of design D6.
  Verify: on 178 through `step:affected`, `packages/lagrange_loop/test/lagrange/loop/drill_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- the copy guard compares the user but not the database
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- "a drill against a live loop is refused"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- the verdict compares the heal time with the detection bound
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- "a drill past its bound is red"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- a clause is printed met when its value is missing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- "the vitals print each retirement clause"

## 7. Gates

- [ ] 7.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 `step:affected` and `precommit` gates. Verify each exits 0, `loop.rehearsal` aside. {tokens: 10000}
