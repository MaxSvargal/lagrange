## 0. Tests first

- [x] 0.1 Write `test/lagrange/loop/ready_worktree_test.exs` (app `lagrange_loop`) with one test per scenario of the specs, each failing before the change and passing after.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- the readiness result ignored; packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the sweep's age doubled
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs:78 -- "a full disk is refused at once, with the floor named and no ticket"
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs:126 -- "an orphaned run directory is swept"
  Verified: the file holds `coding-loop/FR-691/S1`, `S2` and `coding-loop/FR-692/S1` and 4 more; written first, 6 of 7 red on the base (the `ready: false` escape hatch passes as before), 7 green after.

## 1. Readiness

- [x] 1.1 A gate run checks dependencies against `mix.lock`, the warm build and the disk floor before taking a seat, and fetches dependencies when that is the only gap (`coding-loop/FR-691`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- the readiness result ignored, so a refused worktree still takes its seat
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs:84 -- "a full disk is refused at once, with the floor named and no ticket"
  Verified: `Lagrange.Loop.Ready` checks the disk floor of the run's kind (`Gatehouse.Disk`), `mix deps.loadpaths --no-compile` (the lock mismatch of loop item 95a20d74), and `Gatehouse.OpenSpec.Warm.check/1`; a mismatch runs `mix deps.get` once and checks again. `Lagrange.Loop.Gate.check/4` runs it before the route and the local run; a refusal ends `environment` (`:disk` or `:not_ready`, exit 75) with its cause as `fix:`, so the runner parks it as the machine's. Escape hatch: `ready: false`. The FR-691 tests were red before (no fetch, the ticket taken), 5 green after; with the fault 3 failed. The 12 test files that call `Gate.check` pass, 93 tests.

## 2. Cleanup

- [x] 2.1 `/tmp/gl-*` run directories are removed at a green run's end and kept at a red one's, and orphans older than 24 hours are swept (`coding-loop/FR-692`).
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `sweep_run_dirs/2` with an age of 48 hours, so a directory 25 hours old stays
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs:136 -- "an orphaned run directory is swept"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `with_run_dir/2` without its removal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/ready_worktree_test.exs:151 -- "a green run removes its directory, a red run keeps it"
  Verified: `Gatehouse.Tests.Lanes.run_lanes/3` makes its `gl-*` directory through `with_run_dir/2`, removed when the run returns (a red run keeps it until the sweep, `coding-loop/FR-692/S2` as amended by SCR-001), and first calls `sweep_run_dirs/2`, which removes this user's `gl-*` directories last changed over 24 hours ago (another account's stay). Both tests red before, green after. The `lanes*`, `red_stop` and `only_tags` files of gatehouse: 43 of 48 pass; the 5 `lanes_one_compile*` failures fail the same on the base when the test run's `MIX_BUILD_PATH` reaches their fixture lanes. Ticked once SCR-001 was accepted (2026-11-24): the code above is on main, and `ready_worktree_test.exs` ran green in the check host's affected run of lane/lgready-1128 at 74f30ee9e (2026-11-28).
- [x] 2.2 Over 7 days no gate run ends on a lock mismatch or the disk floor, and the `/tmp/gl-*` count stays under 50 (`coding-loop/FR-691`). {no-behavior: moved to verify-finished-changes-on-their-hosts}
