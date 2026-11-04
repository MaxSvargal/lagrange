## 1. Changelogs merge (ship now)

- [x] 1.1 Add `merge=union` for every package changelog and the kit template's to `.gitattributes`; verify `testing/FR-942/S1` and `S2` in a test that merges two scratch branches; oracle: the same merge without the line conflicts.

## 2. The pin table

- [ ] 2.1 Add `ops/baselines/git_pins.tsv` with ex_sandbox's debt row (owner, end 2026-12-01) and the `git_pins` prepush step; verify `platform/FR-109/S1`–`S3` against a scratch remote; oracle: the row edited to name `main` fails today's pin.
- [ ] 2.2 Read release tags in the `git_pins` step and give ex_sandbox's row a tag waiver with the branch debt's owner and end; verify `platform/FR-129/S1` to `S4` against a scratch remote with a tag cut from a branch that lacks the ref; oracle: the waiver removed fails today's pin.
- [ ] 2.3 Ask FoundryStack/ex_sandbox to merge `sandbox-gateway` into `main` and tag a release with `ExSandbox.Mechanism.Gateway`; verify `git ls-tree origin/main` lists `lib/ex_sandbox/mechanism/gateway.ex`.
- [ ] 2.4 Pin the release's commit in the three package `mix.exs` files, set the row to `main` and drop its tag waiver; verify `git_pins` passes and the hosting and browser suites pass.

## 3. The cited namespace's home

- [ ] 3.1 Copy the 46 requirements from Axonn's `openspec/specs/sandbox/spec.md` and `sandbox-deployments/spec.md` at `13b01a9ef`, by script, into `specs/hosting/spec.md` here as ADDED, list `hosting` in the proposal, and decide the contract-only id; verify `openspec validate freeze-the-platform-foundations --strict` and a diff of each copied block against its source.
- [ ] 3.2 Remove the `sandbox` row from `ops/baselines/cited_ids.tsv`; verify `testing/FR-944/S1` and `S2`; oracle: `mix openspec.check` with one added unheld citation fails.

## 4. Ledger ids

- [ ] 4.1 Teach `PromotedPointers` id rows and add `mix gatehouse.openspec.promoted --rekey`; verify `testing/FR-943/S1` and `S2`; oracle: a fixture product row naming a moved platform test passes as an id and fails as a path.
- [ ] 4.2 Fail a living scenario keyed by no test; verify `testing/FR-943/S3`; oracle: deleting one keyed test in a fixture fails the check.
- [ ] 4.3 Hand Axonn the rekey of its 231 `packages/` rows as a change in its tree; verify Axonn's `mix openspec.check` passes after `--rekey`.

## 5. Changelog fallback (hardening)

- [ ] 5.1 Replay the last 13 merges with a changelog in their combined diff under the union driver and record the result here; verify by a table of merge sha and outcome.
- [ ] 5.2 Only if 5.1 shows a duplicated or misplaced line: write per-change fragments under `packages/<p>/changelog.d/`, assembled at release, with the surface check and the upgrade summary reading them; verify `testing/FR-942/S1`, `S2` against fragments. Otherwise delete this task.
