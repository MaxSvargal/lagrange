## Context

Three reuse mechanisms exist today:

| Mechanism | Key | Shared across worktrees | Covers |
|---|---|---|---|
| `verification/FR-069`, `_build/<gate>.passed` | tree hash, plus the diff scope against the recorded tree | no | every step except `compile` |
| `testing/FR-003`, the pass store | the content of a test file's closure | yes, under the git common dir | test files |
| `testing/FR-1125` (approved, unbuilt) | a project's files, lock, path deps, config, tool version | yes | `boundary.packages`, `sobelow` |

`Gatehouse.Step` already carries `paths:` (the globs a step reads) and `inputs` (a function naming what it reads outside the checkout). FR-069 already trusts `paths:` to skip a step across differing trees. This change keys on the same declaration, so it adds no new trust.

## Goals / Non-Goals

**Goals:** a step with `paths:` that passed on some files does not run again on the same files in any worktree.

**Non-Goals:** see proposal.md.

## Decisions

### D1. The key

`sha256` over these, joined by NUL: the step name; for each matched file, sorted by relative path, its path and content; the step's `inputs.()` result; and the check's build. The check's build is `module.module_info(:md5)` of `step.check` when present, and otherwise `gatehouse`'s own `Application.spec(:gatehouse, :vsn)` plus the md5 of the module that defines the step's run function. Files are those `Gatehouse.ChangedFiles` would list as tracked or untracked and not ignored. An `inputs.()` of `nil` gives no key. The match reuses `Gatehouse.Glob`, the same matcher `paths:` uses for the diff scope.

Alternative rejected: key on the git tree object of the matched paths. That misses untracked files, which `verification/FR-069` counts.

### D2. The store

`Gatehouse.Tests.Store.beside(store, "steps")`, one file per key whose content is the warning (empty for a clean pass). `Store.prune/2` already prunes by age, and the `steps` directory joins it. No new format: a key is a file name, as in `testing/FR-003`.

### D3. Order of lookup

In `run_with_ledger/3`, `passed_earlier` checks the worktree ledger (FR-069) first, then the key. The FR-069 row is cheaper, needing no file reads, and it covers steps without `paths:`. A step skipped on a key prints `passed earlier on its inputs` so the summary tells the two apart.

### D4. Enforcement: key misses (`testing/FR-1187`)

The risk is a `paths:` glob that leaves out a file the check reads. The loop host's prepush after each main push runs `--all`. When that run fails a step whose key had a pass, it drops the key and begins the failed ledger row with `key miss`. `mix gatehouse.metrics` (the yield report change) shows misses per step, and a step with a miss gets its `paths:` fixed. This is the same shape as the test closure guard (`Gatehouse.Tests.Affected.misses/1`).

### Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Tests.Store` (`beside/2`, `record/2`, `passed?/2`, `prune/2`) | Adopted for the key store. |
| `Gatehouse.Glob`, `Gatehouse.ChangedFiles` | Adopted for matching and listing files. |
| `Step.paths` and `Step.inputs` | Adopted as the declaration; no new field. |
| `Gatehouse.Catches` ledger | Adopted: a miss is the detail of the failed row, no new column. |
| `testing/FR-1125` project key | Kept separate: `scope:` steps hash a project, not globs. A later change can fold both into one key function once FR-1125 is built. |
| A content-addressed build cache (Bazel, Nx) | Rejected: it would bring a new tool and runtime for a few hundred lines of Elixir over a store that already exists. |

## Risks / Trade-offs

- [A glob misses a read file, and a stale pass slips through precommit] → the next `--all` run catches it (D4). Precommit is not the last gate: the full prepush on main is.
- [Hashing large globs costs more than the step] → task 3 measures each step's hash time against its run time, and a step whose hash takes longer than half its median run is left without a key (`inputs: fn -> nil end`).
- [Concurrent writers to the store] → one file per key, written whole by `File.write!/2`, the same as the test pass store.

## Migration Plan

Additive. Rollback is a revert. Keys left in `steps/` are pruned by age.
