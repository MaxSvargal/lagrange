## 1. Lane reader and the allocator (ship now)

- [ ] 1.1 Add `Gatehouse.Branches.unlanded/1` and the `branches:` settings; verify over a scratch repository with a landed lane, an unlanded lane and its remote twin; oracle: the landed lane is absent and the twin counts once.
- [ ] 1.2 Reproduce on the current code: a scratch repository whose unlanded lane declares `testing/FR-009` while the checkout's highest is `FR-007` answers `FR-008`. Then pass the lane tips to `IdNext.declared/3`; verify `testing/FR-1023/S1` to `S3`; oracle: the reproduction answers `FR-010`.

## 2. The drift report

- [ ] 2.1 Add `mix gatehouse.branches` and the root alias `lagrange.lanes`; verify `testing/FR-1026/S1` to `S5` over the scratch repository; oracle: `git status` and every ref are unchanged after a run.
- [ ] 2.2 Run `mix lagrange.lanes` in Lagrange and compare its `lane/gates` row with `git rev-list --left-right --count` and `git merge-tree --name-only`; verify the counts match.
