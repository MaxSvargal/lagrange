## Why

A step's pass is reused today in two narrow ways. `verification/FR-069` reuses it inside one worktree, from `_build/<gate>.passed`, and only for a recorded tree or a diff scope that skips every changed path. `testing/FR-1125`, approved and not yet built, reuses `boundary.packages` and `sobelow` per project from the shared pass store. Every other step reruns in each new worktree. A lane that passed `doc_links`, `text`, `source_rules` or `registries` on some files reruns them on the land tree, and the land tree reruns them again after a merge of `main` that changed nothing they read. The loop opens a worktree per lane and a land tree per landing, so this repeat is the common case, not the exception.

Test files already work this way: `testing/FR-003` keys a pass by the content of its closure in a store under the git common directory, and any worktree reuses it. This change gives the same treatment to every gate step that declares the files it reads.

## What Changes

- A step with `paths:` gets a content key: a hash over the sorted paths and contents of the tracked and untracked files its globs match, together with the step's name, its `inputs` string and the build of its check. A pass or warning is recorded under that key in the shared pass store. Any worktree that computes the same key reports the step as passed earlier, and keeps the recorded warning.
- A failure, an `:environment` end, an interrupted run and a `--all` run record nothing. `--all` reads no key.
- A full run that fails a step whose current key holds a recorded pass is a key miss: the step's `paths:` leave out a file it reads. The miss is printed, the key is dropped and the miss lands in the catch ledger. This is the same guard `Gatehouse.Tests.Affected.misses/1` gives test closures.
- `testing/FR-1125`'s per-project key stays as it is. It is the `scope:` form of the same idea, and this change covers the `paths:` form.

## Non-Goals

- Steps with `scope:` and no `paths:`, `compile`, and suite steps. Those are covered by `testing/FR-1125`, the compile cache and `testing/FR-003`.
- A remote or cross-machine cache. Passes from the loop host come in through `mix gatehouse.passed.import` as they do now.
- Changing `verification/FR-069`. The worktree ledger stays and is consulted first.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1186`, a step's pass is reused on the content of the paths it reads, and `testing/FR-1187`, a full run that contradicts a key drops it.
- `deployment`: MODIFIED `deployment/FR-263`, the seat clones of a loop host also share the step key store (SCR-005).

## Impact

- `packages/gatehouse/lib/gatehouse/gates.ex`: `run_with_ledger/3` consults the key store after the worktree ledger and records to it.
- `packages/gatehouse/lib/gatehouse/tests/store.ex`: a `steps` directory beside the pass store (`beside/2`), pruned with the rest.
- `packages/gatehouse/lib/gatehouse/catches.ex`: the failed row's detail marks a key miss.
- `packages/gatehouse/lib/gatehouse/gates.ex`, precommit path: `mix precommit` reads and records keys too (SCR-004).
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` and `lagrange-lane-gate`: the `steps` store is linked with the other pass stores (SCR-005).
- `ops/lib/gates.ex` and `packages/gatehouse/lib/gatehouse/steps.ex`: `source_rules`, `replay_keys` and `loop.rehearsal` name their fork in `inputs` (design D1, task 1.6).
- Gate wall time on lanes and land trees drops by the reused steps. The figures are recorded at task 3.
