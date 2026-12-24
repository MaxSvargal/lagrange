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
  Lane note: written in no-check mode. Orchestrator decision 2026-12-03, option (a): park_ceiling opens the fix item `stream:park:<stream>` and places no hold; the cost ceiling still holds. S3 is a new test in `invariants_test.exs`; `stream_cost_test.exs` was left alone (test_integrity). The old assertions that expect the park hold need a person commit: `stream_cost_test.exs` FR-031/S2 ("held naming 0.4 and 0.3"), the FR-031/S1 resume test that parks 10 of 10, the "no converged task in the window" test's last line, and `stream_coder_parks_test.exs` FR-1944/S2. The approved text of `coding-loop/FR-031` (S2) and the delta of `coding-loop/FR-1944` still say the park ratio holds: `scr/001-a-parking-stream-gets-a-fix-item-not-a-hold.md`, accepted by the orchestrator 2026-12-03 (standing grant item 12), aligns them with MODIFIED `coding-loop/FR-031` and `coding-loop/FR-1944` in `specs/coding-loop/spec.md`. The holds snapshot `20261203120000.json` was written by hand without a hash: regenerate it with `mix ash.codegen`.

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
  Lane note: written in no-check mode, tests not run. I5 (idle start), I8 (orphan close, 4 h escalation), I9 (`session:stopped` over `Sessions.stopped/1`) and I10 (sweep under 12 %, two heals) are in `Invariants`; I6 is alert-only over an `:agents_builds` probe; I7 stays the existing `HealthPass.Delivery` check (2 h). The seat, slot, runnable, starter and agents-host probes are options: the health verb does not pass real ones yet (follow-up 7.1).

## 6. Drills and vitals (`coding-loop/FR-1961`)

- [x] 6.1 Write `coding-loop/FR-1961/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/drill_test.exs` over a fake copy and fake events; red on the base, which has no `drill` or `vitals` verb. Then `drill.ex`, the copy guard, the fault list F1 to F15 of design D5, and the `vitals --week` verb of design D6.
  Verify: on 178 through `step:affected`, `packages/lagrange_loop/test/lagrange/loop/drill_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- the copy guard compares the user but not the database
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- "a drill against a live loop is refused"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- the verdict compares the heal time with the detection bound
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- "a drill past its bound is red"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/drill.ex -- a clause is printed met when its value is missing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/drill_test.exs -- "the vitals print each retirement clause"
  Lane note: written in no-check mode, tests not run. Built-in injections cover F4, F5, F9, F11 and F12; the others take their command from the copy's `drill.exs` (`faults:`). The live databases come from `LAGRANGE_LOOP_LIVE_DATABASES`. The vitals count `bridge` events (no bridge script writes one yet), ledger `merge` entries as landings that skipped the queue and ledger `lane` entries as launched lanes; the baseline is the setting `vitals:baseline`. No weekly drill timer yet.

## 7. Follow-ups of the first lane (`coding-loop/FR-1957`, `FR-1959`, `FR-1960`)

- [x] 7.1 Feed the health verb's real inputs into `Lagrange.Loop.Invariants.findings/2`: the mirror's green ref, main tip, landing time and owner, and the newest prove record per repository as `:main` (`Invariants.main/3`), and the seat, slot, runnable, starter and agents-host probes of I5 and I6. Write a test first in `packages/lagrange_loop/test/lagrange/loop/invariants_test.exs` over a fake mirror and a fake prove record that `HealthPass.run/2` raises `main:unproven`; red on the base, where no reader passes `:main`.
  Verify: on 178 through `step:affected`, `invariants_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- `:main` is read but not passed to the checker
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "the health pass reads main's green ref and prove"
  Lane note: written in no-check mode, tests not run. `health --mirrors DIR:DIR` reads each bare mirror; the host unit does not pass `--mirrors` yet (host task). The owner of a landing is not recorded on the mirror, so a red main's hold names the orchestrator. The I5 starter stays unset: the pass alerts and starts nothing. The watch tick now records the runnable change ids as `changes`.

- [x] 7.2 Make every landing path read the hold `landing:<repo>` that `Invariants.main/3` places on a red main (`mix lagrange.land`, the train queue's land step, the steward's auto-land) and refuse the landing naming the hold, except a hotfix that names it. Write the test first over a placed hold; red on the base, where landings never read it.
  Verify: on 178 through `step:affected`, the land test of the path changed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- the hold is read for another repository's name
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs -- "a red main's landing hold stops a landing"
  Lane note: written in no-check mode, tests not run. `Land.held/2` reads the hold; `Land.queued/5` (the runner and the pin bump), the plan landing, the train's lander start and the steward's land action check it, and a `:hotfix` (a row's `hotfix`) naming the hold lands past it. `Land.land/5` itself does not read it: its callers without the loop database (the `land_*` tests) stay as they were. `mix lagrange.land` in `ops` has no loop database, so a person running it by hand is not stopped; the steward's act through it is.

- [x] 7.3 Give change claims and check-host seats the 30-minute lease the loop locks have (design D2, I3): a claim or seat whose holder wrote no event or heartbeat for 30 minutes is released with a `lease:expired` event. Write the tests first in `invariants_test.exs`; red on the base, where only loop locks expire.
  Verify: on 178 through `step:affected`, `invariants_test.exs` and `packages/lagrange_loop/test/lagrange/loop/claims_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- a claim's lease is renewed by any event of the repository
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a claim with no progress is released"
  Lane note: written in no-check mode, tests not run. `Invariants.claims/4` leases the loop's claims (`loop:` holders) on the events of the claimed change; the health pass reads them from `Claims.read/1` and releases through `Claims.release/4`. A lane's claim keeps its 6 h idle lapse: a lane writes no event the checker reads. The check-host seats were not given a new lease here: `lagrange-lane-gate` on the host already frees stale holders (deployment/FR-1605); a 30 min heartbeat lease there is a host task.

- [x] 7.4 Before the unit heal stops a unit, wait up to the 90 s stop timeout for the unit's git child processes to exit (design, Risks), and give the checker the permission it needs to stop and start another account's user units (`systemctl --user -M scope@`, the sudoers rule or polkit rule of `loop_host`). Write the test first over a fake process list with a running `git push`; red on the base, where the heal stops at once.
  Verify: on 178 through `step:affected`, `invariants_test.exs` and `packages/lagrange_host/test/loop_host_hourly_canary_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- the heal does not wait for the git child
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a heal waits for a push to finish"
  Lane note: written in no-check mode, tests not run. The heal polls the unit's cgroup for `git` processes every 5 s, up to 90 s, before the stop, and records `waited_ms`. The permission half (a sudoers or polkit rule in `loop_host` that lets the checker's account stop and start another account's user units) was not written: it is a host and security change for the orchestrator; until it lands, a heal of another account's unit fails at `systemctl` and the alert stays open.
- [x] 7.5 Never stop a run's or an answer's unit to heal it (`coding-loop/FR-1957/S3`, owner 2026-12-13: loops never stall): a run unit is not quiet-stuck, a rising one is an alert with no heal, and the watch alone ends it (`coding-loop/FR-1963`). Write the example table first in `invariants_test.exs`; red on the base, where a run unit silent for 30 min is stopped mid-task.
  Verify: on 178 through `files:` on `invariants_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/invariants.ex -- `run_unit?/1` always false
  Caught-by: packages/lagrange_loop/test/lagrange/loop/invariants_test.exs -- "a run's unit is never stopped, a watch's unit still heals"

## 8. Gates

- [ ] 8.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 `step:affected` and `precommit` gates. Verify each exits 0, `loop.rehearsal` aside. {tokens: 10000} {tier: standard}
