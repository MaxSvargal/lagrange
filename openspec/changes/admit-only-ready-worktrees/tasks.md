## 0. Tests first

- [ ] 0.1 Write `test/lagrange/loop/ready_worktree_test.exs` (app `lagrange_loop`) with one test per scenario of the specs, each failing before the change and passing after.

## 1. Readiness

- [x] 1.1 A gate run checks dependencies against `mix.lock`, the warm build and the disk floor before taking a seat, and fetches dependencies when that is the only gap (`coding-loop/FR-691`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- the readiness result ignored, so a refused worktree still takes its seat
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs:84 -- "a full disk is refused at once, with the floor named and no ticket"
  Verified: `Lagrange.Loop.Ready` checks the disk floor of the run's kind (`Gatehouse.Disk`), `mix deps.loadpaths --no-compile` (the lock mismatch of loop item 95a20d74), and `Gatehouse.OpenSpec.Warm.check/1`; a mismatch runs `mix deps.get` once and checks again. `Lagrange.Loop.Gate.check/4` runs it before the route and the local run; a refusal ends `environment` (`:disk` or `:not_ready`, exit 75) with its cause as `fix:`, so the runner parks it as the machine's. Escape hatch: `ready: false`. The FR-691 tests were red before (no fetch, the ticket taken), 5 green after; with the fault 3 failed. The 12 test files that call `Gate.check` pass, 93 tests.

## 2. Cleanup

- [ ] 2.1 `/tmp/gl-*` run directories are removed at run end, and orphans older than 24 hours are swept (`coding-loop/FR-692`).
- [ ] 2.2 Over 7 days no gate run ends on a lock mismatch or the disk floor, and the `/tmp/gl-*` count stays under 50 (`coding-loop/FR-691`).
