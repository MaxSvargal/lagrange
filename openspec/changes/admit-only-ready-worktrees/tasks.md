## 0. Tests first

- [ ] 0.1 Write `test/lagrange/loop/ready_worktree_test.exs` (app `lagrange_loop`) with one test per scenario of the specs, each failing before the change and passing after.

## 1. Readiness

- [ ] 1.1 A gate run checks dependencies against `mix.lock`, the warm build and the disk floor before taking a seat, and fetches dependencies when that is the only gap (`coding-loop/FR-691`).

## 2. Cleanup

- [ ] 2.1 `/tmp/gl-*` run directories are removed at run end, and orphans older than 24 hours are swept (`coding-loop/FR-692`).
- [ ] 2.2 Over 7 days no gate run ends on a lock mismatch or the disk floor, and the `/tmp/gl-*` count stays under 50 (`coding-loop/FR-691`).
