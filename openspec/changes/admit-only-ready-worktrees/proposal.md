## Why

A loop worktree is admitted to a gate seat (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:105`) before anyone checks that it can run. Many RESHER precommits then fail after a long seat wait on unfetched dependencies, compile errors or a full disk, and the seat is lost. `start-loop-worktrees-from-a-warm-build` (approved) warms the build; this change amends it with an admission check. It does not edit it.

## Evidence

All MEASURED 2026-11-21 from `~/.claude/orchestrator/research-checks-speed-1121.md` (dev1 `/home/dev1/loops/_loop/gates/*.log`, 431 RESHER logs, 2026-11-14 to 2026-11-21):

- 23-31 RESHER precommits stopped on "lock mismatch ... Can't continue due to errors on dependencies" (deps not fetched), 13 or more on compile errors, 5 on the disk floor ("12 MiB free ... below the 1 GiB floor"), and one on "no seat came under its ceiling within 10 minutes".
- Heavy seat waits: 77, median 1974 s, p90 3601 s, 40.6 h.
- The check host holds 1040 `/tmp/gl-*` run directories left from earlier runs (`ls -d /tmp/gl-*`).

Estimate (not measured): about 4 wasted runs a day, about 130 wall minutes of loop latency a day.

## What Changes

- Before a gate run takes a seat, the worktree passes a readiness check: dependencies match `mix.lock` (otherwise `deps.get` runs first), the warm build is for this lock, and the disk is above the floor (`coding-loop/FR-691`).
- The check host removes its `/tmp/gl-*` run directories when their run ends or after a fixed age (`coding-loop/FR-692`).

## Non-Goals

- Changing the seat order or the queue.
- Fixing a compile error; the check only refuses to queue a tree that cannot compile where the cause is the host.

## Impact

`packages/lagrange_loop` (admission), `packages/gatehouse` (run directory cleanup).

## Consumers

- Every loop worktree of Lagrange: it is made ready before it waits for a seat (`packages/lagrange_loop/lib/lagrange/loop/gc.ex`).
  Cost: a `deps.get` the agent would have needed anyway, run before the wait.
  Escape hatch: `--skip-ready-check` queues as now.
- A product's loop, such as RESHER on dev1: the same check on its worktrees (`packages/gatehouse/lib/gatehouse/budget.ex`).
  Cost: the same.
  Escape hatch: the same.
