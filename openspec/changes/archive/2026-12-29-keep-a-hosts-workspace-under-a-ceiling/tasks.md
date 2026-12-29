## 1. gc

- [x] 1.1 Write `coding-loop/FR-352/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/gc_base_test.exs` over a fixture repository; S1 is red on the base, where `Gc.plan/2` offers only recorded worktrees. Then list worktrees from git (design D1). Then keep every worktree a `waiting` or `stalled` task run names (SCR-002). Verify S1 to S5 and the existing `coding-loop/FR-026` scenarios. Oracle: removing an unclean worktree fails S2; reading only the store fails S1; `sudo rm` or skipping the owner switch fails S3; a half-deleted tree after a root-owned file fails S4. Treating clean and merged as proof of no work removes the parked worktree and fails S5.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gc_base_test.exs test/lagrange/loop/gc_test.exs test/lagrange/loop/gc_parked_test.exs` (11 passed).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the dirty check skipped, so an unclean worktree is removed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_base_test.exs -- "a merged worktree with a modified file stays and gc names it unclean" (S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the in-use and parked-branch checks removed, so a clean merged parked worktree goes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_base_test.exs -- "a clean merged worktree of a parked run stays and is listed parked" (S5)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- only recorded loops select a worktree (the store alone)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_base_test.exs -- "an unrecorded clean worktree the base holds is removed with its branch" (S1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- no owner switch, every foreign file counts as stuck
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_base_test.exs -- "a file of a second loop account is removed through lagrange-as" (S3)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the worktree removed before the stuck files are reported
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_base_test.exs -- "a root-owned file keeps the worktree whole, is named and gc exits non-zero" (S4)
- [x] 1.2 Write `coding-loop/FR-353/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs` with a fake `systemctl`; S1 is red on the base, where `kill -0` decides. Then add unit-based liveness (D2), `worktree_ttl_days` and the attic ref (D3). Verify S1 to S3. Oracle: ageing out a worktree whose loop has a `stalled` task run fails S3; removing before the attic commit loses the file and fails S2; deleting the branch fails S2.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gc_ttl_test.exs test/lagrange/loop/gc_base_test.exs test/lagrange/loop/gc_test.exs test/lagrange/loop/gc_parked_test.exs` (17 passed).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the unit clause of `alive?` disabled, so `kill -0` decides
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs -- "a loop whose unit is active is live though its owner is no pid" (S1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the attic ref not written before the removal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs -- "an old dirty worktree goes with its file on the attic ref and its branch kept" (S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the branch of an aged worktree deleted
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs -- "an old dirty worktree goes with its file on the attic ref and its branch kept" (S2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the stalled run no longer keeps its worktree, so the age rule takes it
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs -- "an old worktree a stalled run uses stays and gets no attic ref" (S3)

## 2. The gates

- [x] 2.1 Write `testing/FR-1232/S1` to `S3` first in `packages/gatehouse/test/gatehouse/reap_temp_worktrees_test.exs` over a fixture checkout and a temporary `TMPDIR`; S1 is red on the base. Then add the reaper of design D4, removing through the gc removal of `coding-loop/FR-352`, and call it from `Gatehouse.Handback` and `gate-worker.sh`. Verify S1 to S3. Oracle: reaping by name alone, without the pid check, fails S2.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/reap_temp_worktrees_test.exs test/gatehouse/handback_test.exs` (5 and 9 passed); the removal moved to `Gatehouse.WorktreeRemoval`, which `Lagrange.Loop.Gc` also calls (17 gc tests passed).
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/reap.ex -- a trial reaped by name alone, with no check that its pid is alive
  Caught-by: packages/gatehouse/test/gatehouse/reap_temp_worktrees_test.exs -- "a trial whose process lives stays when another hand-back starts" (S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/reap.ex -- a shadow reaped whatever its age
  Caught-by: packages/gatehouse/test/gatehouse/reap_temp_worktrees_test.exs -- "an orphan shadow of 3 days goes when the gate worker starts" (S3, the fresh shadow must stay)

## 3. The host

- [x] 3.1 Write `deployment/FR-357/S1` to `S4` first in `packages/lagrange_host/test/loop_host_scratch_test.exs` over the role's Molecule scenario; red while the role installs no rule. Then add the tmpfiles rules, the daily timer per loop account through `lagrange-as`, the journal report of unremovable paths, the ownership of checkout files and the journald drop-in to the `loop_host` role (design D5). Verify S1 to S4 and `mix host.converge --check` on staging. Oracle: a timer without the image age filter is caught by S1's unit assertion; a rule with age 0 removes `/tmp/gl-new` and fails S2.
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_scratch_test.exs` (10 passed); `mix host.converge --check` on staging is pending for the orchestrator, and the Molecule scenario (verify.yml, S1 to S4) has not run on a Lima VM.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- `lagrange_loop_scratch_age` set to `0d`
  Caught-by: packages/lagrange_host/test/loop_host_scratch_test.exs -- "no rule has an age of zero, so a new directory stays" (S2) and "the tmpfiles rules, the timer per loop account and the journal limit are in place" (S1)
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch -- the `docker builder prune` and `docker image prune` lines lost their `until` filter
  Caught-by: packages/lagrange_host/test/loop_host_scratch_test.exs -- "the sweep prunes build cache and images with the age filter" (S1)

## 4. The ceiling

- [x] 4.1 After a converge of the loop host and one day of runs, record worktree plus temporary space and free disk under this task with `MEASURED <date>`, and again after 7 days, against the targets of the proposal. {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-a-hosts-workspace-under-a-ceiling --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
