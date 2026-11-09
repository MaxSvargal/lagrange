## 1. Lane reader and the allocator (ship now)

- [ ] 1.1 Add `Gatehouse.Branches.unlanded/1` and the `branches:` settings; verify over a scratch repository with a landed lane, an unlanded lane and its remote twin; oracle: the landed lane is absent and the twin counts once.
- [ ] 1.2 Reproduce on the current code: a scratch repository whose unlanded lane declares `testing/FR-009` while the checkout's highest is `FR-007` answers `FR-008`. Then pass the lane tips to `IdNext.declared/3`; verify `testing/FR-1023/S1` to `S3`; oracle: the reproduction answers `FR-010`.

## 2. The drift report

- [ ] 2.1 Add `mix gatehouse.branches`, whose output names `mix lagrange.lanes` for worktrees; verify `testing/FR-1026/S1` to `S5` over the scratch repository; oracle: `git status` and every ref are unchanged after a run.
- [ ] 2.2 Run `mix gatehouse.branches` in Lagrange and compare its `lane/gates` row with `git rev-list --left-right --count` and `git merge-tree --name-only`; verify the counts match.

## 3. Landing

- [ ] 3.1 Add the fail-fast mode to `Gatehouse.Gates.run/2` and the `affected` step's partitions; verify `testing/FR-1028/S3` over a fixture gate with a failing fast partition and a slow one; oracle: on the current code the gate waits for the slow partition.
- [ ] 3.2 Add `Gatehouse.Land` with the reset of D5, the lanes one at a time of D6 and the conflict rule of D9; verify `testing/FR-1027/S1` to `S5` over a scratch repository with a bare remote; oracle: `land.sh` under bash on S5 exits 3, not 4.
- [ ] 3.3 Wrap each lane's gate and push in `HeavyRun.hold/2`, and run the push gate before the push; verify `testing/FR-1028/S1`, `S2` and `S4` with `GATEHOUSE_HEAVY_PORT` set; oracle: S2's hook reports every step passed earlier.
- [ ] 3.4 Add the verdict line, the exit codes, the push retry and the fast-forward rule, then `mix gatehouse.land` and the root alias `lagrange.land`; verify `testing/FR-1029/S1` to `S4`; oracle: S1's `| tail -1` line names the exit code.
- [ ] 3.5 Land one real lane with `mix lagrange.land` and compare its verdict with `git log origin/main` and the catch ledger's rows for that run.
