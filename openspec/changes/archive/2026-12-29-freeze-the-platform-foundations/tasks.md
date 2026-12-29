## 1. Changelogs merge (ship now)

- [x] 1.1 Add `merge=union` for every package changelog and the kit template's to `.gitattributes`; verify `testing/FR-942/S1` and `S2` in a test that merges two scratch branches; oracle: the same merge without the line conflicts.
  Fault-injection: .gitattributes -- package changelogs take git's text merge instead of `merge=union`
  Caught-by: ops/test/changelog_merge_test.exs -- "testing/FR-942/S1 two new entries merge in packages/lagrange_demo/CHANGELOG.md"

## 2. The pin table

- [x] 2.1 Add `ops/baselines/git_pins.tsv` with ex_sandbox's debt row (owner, end 2026-12-01) and the `git_pins` prepush step; verify `platform/FR-109/S1`–`S3` against a scratch remote; oracle: the row edited to name `main` fails today's pin.
  - Verify: `packages/gatehouse/test/gatehouse/git_pins_test.exs` keys `platform/FR-109/S1`–`S3` against a scratch remote; run by the orchestrator's end-of-batch gate (operator mode: no checks in the lane).
  - Decision: ex_sandbox's row names `main` with no debt. Since `711a2febbe` the three packages pin `v1.14.1` (`51e8f92e`), which FoundryStack/ex_sandbox's `main` holds; the debt row the task names would describe a pin that no longer exists. `ash_sandbox` (`v0.2.1`) and `lucide` (`1.48.0`) are git pins too and get `main` rows; both refs sit on their remotes' `main` (read 2026-12-03).
  Fault-injection: packages/gatehouse/lib/gatehouse/git_pins.ex -- a ref outside the row's branch no longer fails
  Caught-by: packages/gatehouse/test/gatehouse/git_pins_test.exs -- "platform/FR-109/S1 a ref on a side branch only fails naming the branch that holds it"
- [x] 2.2 Read release tags in the `git_pins` step and give ex_sandbox's row a tag waiver with the branch debt's owner and end; verify `platform/FR-129/S1` to `S4` against a scratch remote with a tag cut from a branch that lacks the ref; oracle: the waiver removed fails today's pin.
  - Verify: `git_pins_test.exs` keys `platform/FR-129/S1`–`S4` against a scratch remote, S2 with `v1.2.0` cut on `main` after the side branch; run by the orchestrator's end-of-batch gate.
  - Decision: ex_sandbox's row carries no tag waiver, since `v1.14.1` holds its ref. A release tag is `v1.2.3` or `1.2.3`: lucide tags its releases without the `v` (`1.48.0`), and the stricter form would fail a pin on a real release.
  Fault-injection: packages/gatehouse/lib/gatehouse/git_pins.ex -- a ref in no release tag is never a failure
  Caught-by: packages/gatehouse/test/gatehouse/git_pins_test.exs -- "platform/FR-129/S1 an untagged ref fails naming the newest tag on the row's branch"
- [x] 2.3 Ask FoundryStack/ex_sandbox to merge `sandbox-gateway` into `main` and tag a release with `ExSandbox.Mechanism.Gateway`; verify `git ls-tree origin/main` lists `lib/ex_sandbox/mechanism/gateway.ex`. {no-behavior: an upstream request}
  - Verify: done upstream before this lane. In a fresh fetch of FoundryStack/ex_sandbox (2026-12-03), `git ls-tree -r origin/main` lists `lib/ex_sandbox/mechanism/gateway.ex`, and its release tags run to `v1.14.1`, which holds the locked ref `51e8f92e`.
- [x] 2.4 Pin the release's commit in the three package `mix.exs` files, set the row to `main` and drop its tag waiver; verify `git_pins` passes and the hosting and browser suites pass. {no-behavior: a pin bump}
  - Verify: the three `mix.exs` files pin `tag: "v1.14.1"` since `711a2febbe`, and the row names `main` with no waiver from 2.1. `Gatehouse.GitPins.check/2` on this tree against the live remotes returned `%{failing: [], debt: []}` (2026-12-03). The hosting and browser suites ran green when `711a2febbe` landed; this lane changes neither package.

## 3. The cited namespace's home

- [x] 3.1 Copy the 46 requirements from Axonn's `openspec/specs/sandbox/spec.md` and `sandbox-deployments/spec.md` at `13b01a9ef`, by script, into `specs/hosting/spec.md` here as ADDED, list `hosting` in the proposal, and decide the contract-only id; verify `openspec validate freeze-the-platform-foundations --strict` and a diff of each copied block against its source. {no-behavior: a spec row copied}
  - Verify: the ids are `CitedIds.unheld/1`'s `sandbox` citations on this tree (47 distinct); a script cut each `### Requirement` block from the two specs at `13b01a9ef` (29 and 17). `openspec validate freeze-the-platform-foundations --strict`: valid. Each of the 46 delta blocks occurs byte for byte in its source.
  - Decision: `sandbox/FR-232` appears only in Axonn's derived `contract.md`, echoing `Lagrange.Hosting.ApplicationSecret`'s `declare` description; no spec holds it, so the citation leaves the description and the text stays. Adopting it would mean writing a requirement, which this change rules out.
- [x] 3.2 Remove the `sandbox` row from `ops/baselines/cited_ids.tsv`; verify `testing/FR-944/S1` and `S2`; oracle: `mix openspec.check` with one added unheld citation fails.
  - Verify: `CitedIds.counts/1` on this tree has no `sandbox` key; `cited_ids_test.exs` keys `testing/FR-944/S1` and `S2`, run by the orchestrator's end-of-batch gate. `CitedIds` needed no change: a namespace without a row already has a ceiling of zero.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/cited_ids.ex -- a namespace without a row takes its own count as the ceiling
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/cited_ids_test.exs -- "testing/FR-944/S2 a citation no spec holds fails at a ceiling of zero"

## 4. Ledger ids

- [x] 4.1 Teach `PromotedPointers` id rows and add `mix gatehouse.openspec.promoted --rekey`; verify `testing/FR-943/S1` and `S2`; oracle: a fixture product row naming a moved platform test passes as an id and fails as a path.
  - Verify: `promoted_pointers_test.exs` keys `testing/FR-943/S1` (an id row passes before and after the platform test moves; the same row as the old path fails) and `S2` (a path into the upstream fails naming the row and the id, and `PromotedPointers.rekey/3` rewrites it to the id); run by the orchestrator's end-of-batch gate.
  - Decision: a path into an upstream fails only when its test keys a scenario id, so `testing/FR-080/S3`'s upstream path to a test with no key still resolves and `--rekey` lists such rows as left. The id is read from the default key tags, `subject:` and `scenario:` (`@tag`, `@describetag`, `@moduletag`, a behaviour suffix dropped), under `test/`, `apps/*/test/` and `packages/*/test/` of the root and each upstream. `--rekey` prefers the archived `contract.yaml` scenario for the row's test when the file keys it, else the file's first key.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/promoted_pointers.ex -- an id row is read as a file path when looking for stale rows
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/promoted_pointers_test.exs -- "testing/FR-943/S1 a moved platform test keeps an id row passing"
- [x] 4.2 Fail a living scenario keyed by no test; verify `testing/FR-943/S3`; oracle: deleting one keyed test in a fixture fails the check.
  - Verify: `scenario_links_test.exs` keys `testing/FR-943/S3`: two scenarios each keyed by one test file, no `unlinked` finding; the second file deleted, `ScenarioLinks` names its scenario. Run by the orchestrator's end-of-batch gate.
  - Decision: no code change. `ScenarioLinks`' `unlinked` rule already fails a living scenario no test keys, and a linked scenario holds no baseline row (`baselined_linked` makes it leave), so deleting its last test fails the check.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- an unlinked scenario is never reported
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scenario_links_test.exs -- "testing/FR-943/S3 deleting the last test keying a living scenario fails naming it"
- [x] 4.3 Hand Axonn the rekey of its 231 `packages/` rows as a change in its tree; verify Axonn's `mix openspec.check` passes after `--rekey`. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}

## 5. Changelog fallback (hardening)

- [x] 5.1 Replay the last 13 merges with a changelog in their combined diff under the union driver and record the result here; verify by a table of merge sha and outcome. {no-behavior: a replay record}
  - Verify: the 13 newest first-parent merges of `main` (at `46282fbd4`) whose `git show --cc` names a package `CHANGELOG.md`, each replayed in a scratch clone (parent 2 merged onto parent 1) with `merge=union` forced in `.git/info/attributes`, and each changelog compared with the recorded merge's. The same replay under `merge=text` conflicts in 17 of the 19 files.

    | Merge | Date | Changelogs | Union outcome |
    |---|---|---|---|
    | `aeae7ead1` | 2026-12-01 | gatehouse, gatehouse_openspec, lagrange_host, lagrange_test_kit | identical |
    | `95457f8bc` | 2026-11-28 | gatehouse_openspec, lagrange_admin_kit | gatehouse_openspec: both entries kept whole under `## Unreleased`, in the other order; lagrange_admin_kit identical |
    | `af986f08f` | 2026-11-26 | gatehouse | identical |
    | `4af1cf220` | 2026-11-26 | gatehouse | identical |
    | `7e003a8c0` | 2026-11-20 | gatehouse | identical |
    | `8f1e4f863` | 2026-11-20 | gatehouse, lagrange_host | identical |
    | `4c1f39507` | 2026-11-19 | gatehouse | identical |
    | `0883d4a65` | 2026-11-19 | gatehouse | identical |
    | `38f24ae88` | 2026-11-18 | gatehouse | identical |
    | `bd51226d1` | 2026-11-18 | gatehouse | identical |
    | `b419aa574` | 2026-11-17 | gatehouse | identical |
    | `bea61d79a` | 2026-11-17 | gatehouse | identical |
    | `11a6a88ec` | 2026-11-11 | gatehouse, gatehouse_openspec | identical |

  - Decision: no duplicated or misplaced line, so 5.2 (changelog fragments) is deleted as it directs. The one order difference keeps each entry whole in the section the hand merge put it in; `testing/FR-942` asks for both entries kept, not an order.
