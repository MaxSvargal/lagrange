## 1. Changelogs merge (ship now)

- [x] 1.1 Add `merge=union` for every package changelog and the kit template's to `.gitattributes`; verify `testing/FR-942/S1` and `S2` in a test that merges two scratch branches; oracle: the same merge without the line conflicts.

## 2. The pin table

- [x] 2.1 Add `ops/baselines/git_pins.tsv` with ex_sandbox's debt row (owner, end 2026-12-01) and the `git_pins` prepush step; verify `platform/FR-109/S1`–`S3` against a scratch remote; oracle: the row edited to name `main` fails today's pin.
  - Verify: `packages/gatehouse/test/gatehouse/git_pins_test.exs` keys `platform/FR-109/S1`–`S3` against a scratch remote; run by the orchestrator's end-of-batch gate (operator mode: no checks in the lane).
  - Decision: ex_sandbox's row names `main` with no debt. Since `711a2febbe` the three packages pin `v1.14.1` (`51e8f92e`), which FoundryStack/ex_sandbox's `main` holds; the debt row the task names would describe a pin that no longer exists. `ash_sandbox` (`v0.2.1`) and `lucide` (`1.48.0`) are git pins too and get `main` rows; both refs sit on their remotes' `main` (read 2026-12-03).
  - Fault-injection: a scratch row naming `main` for a ref only `sandbox-gateway` holds.
  - Caught-by: `platform/FR-109/S1` in `git_pins_test.exs`.
- [x] 2.2 Read release tags in the `git_pins` step and give ex_sandbox's row a tag waiver with the branch debt's owner and end; verify `platform/FR-129/S1` to `S4` against a scratch remote with a tag cut from a branch that lacks the ref; oracle: the waiver removed fails today's pin.
  - Verify: `git_pins_test.exs` keys `platform/FR-129/S1`–`S4` against a scratch remote, S2 with `v1.2.0` cut on `main` after the side branch; run by the orchestrator's end-of-batch gate.
  - Decision: ex_sandbox's row carries no tag waiver, since `v1.14.1` holds its ref. A release tag is `v1.2.3` or `1.2.3`: lucide tags its releases without the `v` (`1.48.0`), and the stricter form would fail a pin on a real release.
  - Fault-injection: a scratch row on `sandbox-gateway` without `tag: none` for an untagged ref.
  - Caught-by: `platform/FR-129/S1` in `git_pins_test.exs`.
- [x] 2.3 Ask FoundryStack/ex_sandbox to merge `sandbox-gateway` into `main` and tag a release with `ExSandbox.Mechanism.Gateway`; verify `git ls-tree origin/main` lists `lib/ex_sandbox/mechanism/gateway.ex`.
  - Verify: done upstream before this lane. In a fresh fetch of FoundryStack/ex_sandbox (2026-12-03), `git ls-tree -r origin/main` lists `lib/ex_sandbox/mechanism/gateway.ex`, and its release tags run to `v1.14.1`, which holds the locked ref `51e8f92e`.
- [x] 2.4 Pin the release's commit in the three package `mix.exs` files, set the row to `main` and drop its tag waiver; verify `git_pins` passes and the hosting and browser suites pass.
  - Verify: the three `mix.exs` files pin `tag: "v1.14.1"` since `711a2febbe`, and the row names `main` with no waiver from 2.1. `Gatehouse.GitPins.check/2` on this tree against the live remotes returned `%{failing: [], debt: []}` (2026-12-03). The hosting and browser suites ran green when `711a2febbe` landed; this lane changes neither package.

## 3. The cited namespace's home

- [x] 3.1 Copy the 46 requirements from Axonn's `openspec/specs/sandbox/spec.md` and `sandbox-deployments/spec.md` at `13b01a9ef`, by script, into `specs/hosting/spec.md` here as ADDED, list `hosting` in the proposal, and decide the contract-only id; verify `openspec validate freeze-the-platform-foundations --strict` and a diff of each copied block against its source.
  - Verify: the ids are `CitedIds.unheld/1`'s `sandbox` citations on this tree (47 distinct); a script cut each `### Requirement` block from the two specs at `13b01a9ef` (29 and 17). `openspec validate freeze-the-platform-foundations --strict`: valid. Each of the 46 delta blocks occurs byte for byte in its source.
  - Decision: `sandbox/FR-232` appears only in Axonn's derived `contract.md`, echoing `Lagrange.Hosting.ApplicationSecret`'s `declare` description; no spec holds it, so the citation leaves the description and the text stays. Adopting it would mean writing a requirement, which this change rules out.
- [x] 3.2 Remove the `sandbox` row from `ops/baselines/cited_ids.tsv`; verify `testing/FR-944/S1` and `S2`; oracle: `mix openspec.check` with one added unheld citation fails.
  - Verify: `CitedIds.counts/1` on this tree has no `sandbox` key; `cited_ids_test.exs` keys `testing/FR-944/S1` and `S2`, run by the orchestrator's end-of-batch gate. `CitedIds` needed no change: a namespace without a row already has a ceiling of zero.
  - Fault-injection: one `sandbox` citation no spec holds, added to a fixture tree without the row.
  - Caught-by: `testing/FR-944/S2` in `cited_ids_test.exs`.

## 4. Ledger ids

- [x] 4.1 Teach `PromotedPointers` id rows and add `mix gatehouse.openspec.promoted --rekey`; verify `testing/FR-943/S1` and `S2`; oracle: a fixture product row naming a moved platform test passes as an id and fails as a path.
  - Verify: `promoted_pointers_test.exs` keys `testing/FR-943/S1` (an id row passes before and after the platform test moves; the same row as the old path fails) and `S2` (a path into the upstream fails naming the row and the id, and `PromotedPointers.rekey/3` rewrites it to the id); run by the orchestrator's end-of-batch gate.
  - Decision: a path into an upstream fails only when its test keys a scenario id, so `testing/FR-080/S3`'s upstream path to a test with no key still resolves and `--rekey` lists such rows as left. The id is read from the default key tags, `subject:` and `scenario:` (`@tag`, `@describetag`, `@moduletag`, a behaviour suffix dropped), under `test/`, `apps/*/test/` and `packages/*/test/` of the root and each upstream. `--rekey` prefers the archived `contract.yaml` scenario for the row's test when the file keys it, else the file's first key.
  - Fault-injection: a fixture row naming the moved platform test by its old path.
  - Caught-by: `testing/FR-943/S1` in `promoted_pointers_test.exs` (the dangling finding).
- [x] 4.2 Fail a living scenario keyed by no test; verify `testing/FR-943/S3`; oracle: deleting one keyed test in a fixture fails the check.
  - Verify: `scenario_links_test.exs` keys `testing/FR-943/S3`: two scenarios each keyed by one test file, no `unlinked` finding; the second file deleted, `ScenarioLinks` names its scenario. Run by the orchestrator's end-of-batch gate.
  - Decision: no code change. `ScenarioLinks`' `unlinked` rule already fails a living scenario no test keys, and a linked scenario holds no baseline row (`baselined_linked` makes it leave), so deleting its last test fails the check.
  - Fault-injection: the fixture's `refuse_test.exs` deleted.
  - Caught-by: `testing/FR-943/S3` in `scenario_links_test.exs`.
- [ ] 4.3 Hand Axonn the rekey of its 231 `packages/` rows as a change in its tree; verify Axonn's `mix openspec.check` passes after `--rekey`.

## 5. Changelog fallback (hardening)

- [ ] 5.1 Replay the last 13 merges with a changelog in their combined diff under the union driver and record the result here; verify by a table of merge sha and outcome.
- [ ] 5.2 Only if 5.1 shows a duplicated or misplaced line: write per-change fragments under `packages/<p>/changelog.d/`, assembled at release, with the surface check and the upgrade summary reading them; verify `testing/FR-942/S1`, `S2` against fragments. Otherwise delete this task.
