## Context

See proposal.md, Why. Facts read for this design:

- `packages/lagrange_browser/mix.exs:53`, `lagrange_hosting/mix.exs:85` and `lagrange_model_access/mix.exs:110` pin `ex_sandbox` at `ref: "1bd299832fe3426472e60b8de63aa4867dec920a"`. In FoundryStack/ex_sandbox, only `origin/sandbox-gateway` holds that commit; `origin/main` holds no `lib/ex_sandbox/mechanism/gateway*` file, the branch is 23 commits ahead of `main` and 4 behind, and `v1.11.0` is `08570ab Release 1.11.0` on `main`.
- 20 package `CHANGELOG.md` files, each with one `## Unreleased` section of bullets. `Gatehouse.PackageSurface.Api` reads `### Breaking`; `mix lagrange.upgrade` diffs a package's changelog between two refs. `.gitattributes` registers the `bookkeeping` driver for ceilings and baselines, not changelogs. 13 of the last 60 merges into `main` have a changelog in their combined diff.
- `Gatehouse.OpenSpec.PromotedPointers` reads `change<TAB>test<TAB>live` rows and repairs a dead `live` path from git renames (`testing/FR-023`), which works only inside one repository. Axonn's ledger has 231 rows whose `live` names `packages/...`, Lagrange paths; all 231 resolve on Lagrange `main` today, after the repair that followed the breakage.
- `Gatehouse.OpenSpec.CitedIds` counts unheld citations outside `openspec/`. Lagrange cites 55 distinct `sandbox` ids; the `hosting` spec holds 4. Of the other 51, Axonn's `openspec/specs/sandbox/spec.md` holds 29 and `sandbox-deployments/spec.md` 17, open Lagrange changes hold 4 (`count-a-missing-host-capability-as-the-hosts`, `fail-a-boot-that-cannot-serve`, `tell-the-operator-about-host-trouble`), and one appears only in Axonn's `openspec/specs/sandbox/contract.md`.

## Goals / Non-Goals

**Goals:** the ex_sandbox pin on a released commit; no hand-resolved changelog hunks; ledger rows that survive a platform file move; a zero `sandbox` ceiling.

**Non-Goals:** a general vendoring policy for git deps; renumbering the adopted ids.

## Decisions

### D1. A pin table, checked against the remote

`ops/baselines/git_pins.tsv` holds `<dependency><TAB><branch>[<TAB><owner><TAB><end>]`. The `git_pins` step reads each git dep's locked ref from `mix.lock`, runs `git ls-remote` and `git fetch --depth` into a cache under `_build/`, and asks `git branch -r --contains`. A row without owner and end must name the release branch. The step runs in prepush, where the network is already needed to push. Alternative: read `deps/<dep>/.git`. Rejected: Mix fetches the ref, not the branches.

### D1a. The ref must also sit in a release tag

The same step asks `git tag --contains <ref>` in the cache and keeps tags matching `v<major>.<minor>.<patch>`. A ref that no such tag holds fails, naming the dependency, the ref and the newest tag on the row's branch. A row may carry `tag: none` with an owner and an end date, which ex_sandbox's row does until its release from `main` is tagged. Reachability is ancestry, so a tag cut from a branch without the pinned commit, as `v1.10.0` and `v1.11.0` were, never satisfies the check. Alternative: check that the tag holds a named module. Rejected, because ancestry already implies it and needs no list of modules.

### D2. ex_sandbox's merge is upstream work

The merge of `sandbox-gateway` into ex_sandbox's `main` and a release tag land in FoundryStack/ex_sandbox, through its own review. Lagrange then pins the tag's commit in the three package `mix.exs` files and its row names `main`. The interim row names `sandbox-gateway` with the owner and an end date of 2026-12-01.

### D3. Git's union driver first, fragments only if it fails

`.gitattributes` gains `packages/*/CHANGELOG.md merge=union` and the kit's template changelog. Union keeps both sides' added lines and needs no `mix setup` registration, and every changelog reader keeps working because the file stays one file. The brief proposed per-change fragment files; they would make every reader assemble them first. Fragments are task 5.2, taken only if the scenarios show union duplicating or misplacing lines, the known case being both branches editing the same line, such as a version heading at release.

### D4. Ids for cross-repository rows

A `live` value matching `<namespace>/FR-<n>/S<k>` is an id. `PromotedPointers` resolves an id row by finding the test that keys it with `@describetag scenario:` or `@moduletag scenario:` in the dependency's source under `deps/lagrange`, and a path row into `packages/` of a dependency fails with the id its file keys. `mix gatehouse.openspec.promoted --rekey` rewrites such rows mechanically. On Lagrange's side, FR-943/S3 reuses `Gatehouse.OpenSpec.ScenarioLinks`, which already links scenarios to keyed tests.

### D5. Adoption copies requirements with their ids

As `adopt-the-hosting-requirements` did for four ids, the 46 requirements move into this change's `specs/hosting/spec.md` as ADDED, text unchanged, ids unchanged. The one held only by Axonn's contract becomes a requirement here or its citation goes; task 3.1 decides from its text. The four held by open changes stay with them. Once archived, the namespace's unheld count is zero, the row goes, and FR-944/S2 holds at zero. Axonn then deletes its copies so one repository holds each id.

### Enforcement

FR-109 and FR-129 by the `git_pins` prepush step; FR-942 by a test merging two scratch branches with the repository's `.gitattributes`; FR-943 by `PromotedPointers` and `ScenarioLinks` in `mix openspec.check`; FR-944 by `CitedIds` in `mix openspec.check`.

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Bookkeeping` debt rows (`give-every-ratchet-an-owner-and-an-end`) | Reused for the pin row's owner and end date. |
| git's `union` merge driver | Adopted for changelogs. |
| The `bookkeeping` merge driver | Rejected for changelogs: it merges rows by key, and changelog bullets have none. |
| `Gatehouse.OpenSpec.PromotedPointers` | Extended with id rows. |
| `Gatehouse.OpenSpec.ScenarioLinks` | Reused for the deleted-grader check. |
| `Gatehouse.OpenSpec.CitedIds` | Unchanged; its row falls. |
| `adopt-the-hosting-requirements` (archived) | Followed as the adoption pattern. |

## Risks / Trade-offs

- [The pin check needs the network] → It runs in prepush only. Offline, it fails naming the remote, as `testing/FR-924` asks of a blocking check.
- [Union merges a bullet into the wrong section when both sides add a heading] → FR-942/S2 covers the one reader that cares; task 5.2 is the fallback.
- [46 copied requirements are a large delta] → Text is copied by a script from one Axonn commit and diffed against the source.
- [ex_sandbox's `main` and `sandbox-gateway` have diverged by 4 commits] → The merge is the ex_sandbox maintainers' call; the debt row's end date is the prompt.

## Migration Plan

Task 1 lands first and alone. Task 4 lands in Lagrange before Axonn rekeys its ledger. Task 3 lands with the archive. Rollback is a revert of each.
