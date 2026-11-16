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

Decision (2026-11-16, accepted by the person under standing permission 13): the check's build is the md5 of every module of the application that defines `step.check` and of the application that defines the step's run function, or of that module alone when it belongs to no application. The md5 of the run module and `gatehouse`'s version alone miss the code the run calls: a step defined in `Ops.Gates` whose rule lives in another `ops` module, or a `gatehouse` rule edited in this repository under an unchanged version, would keep its key and pass on the old rule. The cost is a lower hit rate: an edit to any module of that application reruns its keyed steps.

Decision (2026-11-17, found by measuring task 3.1): a module counts by the content of its source file, with the Elixir and OTP versions, and by its md5 only when it has no readable source. Each worktree compiles its own `_build`, and a module that holds its own path compiles to other bytes in each one: MEASURED 2026-11-17 on the Mac seat, 9 of the 289 modules of `lagrange_ops` and `gatehouse` had another md5 in a second worktree of the same commit (`Ops.Gates` and its `@root Path.expand("../..", __DIR__)` among them), so all 18 keyed prepush steps missed their key there and no pass crossed a worktree. The cost: a change to a macro of another application that rewrites this application's code keeps the key, as a change to a function it calls already does; the `--all` run of D4 catches either.

Decision (2026-11-16, found by the `verification/FR-1180/S2` test): the matched files also include every file whose change runs every step whole, `.gatehouse.exs` and the `tests:` globals (`Gatehouse.Tests.Settings.whole?/2`, shared with the since-ref scope). Without them a key hit skips a step after a `mix.lock` or `config/**` change that FR-1180 runs whole, so a dependency upgrade would keep an old pass.

Decision (2026-11-17, by the person (owner)): a keyed step whose run reads the diff against the base names that base in its `inputs` string: the sha of the commit the diff is taken against (`Gatehouse.Base.fork/2` of `Gatehouse.Base.ref/1`), or the reason `Gatehouse.Base.skip/2` gives for not diffing. These are `source_rules` (its test integrity rule), `replay_keys` and `loop.rehearsal` (task 1.6). The same files against another fork can give another verdict, and no `paths:` glob can name a commit. The cost: these three rerun once the fork moves, while a lane and its land tree, cut from the same `main`, still share a fork.

### D2. The store

`Gatehouse.Tests.Store.beside(store, "steps")`, one file per key whose content is the warning (empty for a clean pass). `Store.prune/2` already prunes by age, and the `steps` directory joins it. No new format: a key is a file name, as in `testing/FR-003`.

### D3. Order of lookup

In `run_with_ledger/3`, `passed_earlier` checks the worktree ledger (FR-069) first, then the key. The FR-069 row is cheaper, needing no file reads, and it covers steps without `paths:`. A step skipped on a key prints `passed earlier on its inputs` so the summary tells the two apart.

`mix precommit` reads and records keys the same way, after its tree verdict (`testing/FR-1113`) and its diff scope: a step the diff leaves `:unaffected` is not looked up, and a step the diff reaches is skipped on a recorded key. `mix precommit --all` reads none. (SCR-004.)

On a loop host the key store is linked into each seat clone and lane gate clone with the other pass stores (`deployment/FR-263`, SCR-005), so a key recorded in one clone is read in every other clone of the account.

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
- [Hashing large globs costs more than the step] → task 3 measures each step's hash time against its run time, and a step whose hash takes longer than half its mean run is left without a key (`inputs: fn -> nil end`).
- [Concurrent writers to the store] → one file per key, written whole by `File.write!/2`, the same as the test pass store.

## Migration Plan

Additive. Rollback is a revert. Keys left in `steps/` are pruned by age.

## Open Questions

- **No run passes `--all` yet, so D4 catches no miss in practice.** No `lagrange_host` role or script runs `mix prepush --all`. Decided 2026-11-16 by the person (standing permission 13): the loop host's post-push prepush passes `--all`, built as its own follow-up `run-the-post-push-prepush-with-all` (a `lagrange_host` role change), not in this change.
- **`--all` keeps the `verification/FR-069` ledger.** That ledger trusts `paths:` too, so an `--all` run skips a step its ledger row covers and catches the miss only once a green run has removed the ledger. Decided 2026-11-16 by the person: leave it.
- **Task 3.1 measures a gate that reads no key.** `mix precommit` does not call `run_with_ledger/3`. Raised as `scr/001-measure-the-key-on-prepush-land-trees.md`.
- **The `testing/FR-1186` text leaves out the globals of the second D1 decision.** Raised as `scr/002-key-the-whole-run-globals.md`.
- **The median run makes a key look dearer than it is.** Raised as `scr/003-weigh-the-hash-against-the-mean-run.md`; accepted 2026-11-17, task 3.1 weighs the hash against the mean run.
- **A precommit reads no key.** Raised as `scr/004-read-and-record-keys-at-precommit.md`; accepted 2026-11-17, task 1.4.
- **A loop host's seat clones do not share the key store.** Raised as `scr/005-share-the-step-keys-across-seat-clones.md`; accepted 2026-11-17, task 1.5.
