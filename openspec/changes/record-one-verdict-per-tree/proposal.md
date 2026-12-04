## Why

A green gate run is recorded in two stores with two keys, and the push
hook reads the one that does not travel. Read on `server/main` at
`56e74905a` (design.md, Grounding):

- **Two stores.** `_build/<gate>.passed` is per worktree and keyed by
  commit (`packages/gatehouse/lib/gatehouse/gates.ex:1390`, written by
  `record_commit/3` at `:1201-1212`); it also holds the per-step "passed
  earlier" rows. `gatehouse/verdicts.jsonl` in the common git directory
  is keyed by tree and holds `precommit`, `handback` and
  `openspec.check` verdicts (`packages/gatehouse/lib/gatehouse/verdicts.ex:1-15`).
- **The push hook reads the per-worktree file.** `pre-push` calls
  `mix gatehouse.passed prepush <sha>` (`priv/githooks/pre-push:28-33`),
  which reads `_build/prepush.passed` (`packages/gatehouse/lib/gatehouse/gates.ex:1377-1386`). A pass made
  in another worktree or on the loop host is not seen until
  `mix gatehouse.passed.import` copies it over ssh
  (`pass_import.ex:206`, called by `handback/host.ex:118`).
- **A pass is recorded by an alias step.** A product appends
  `gatehouse.passed.record prepush` to its own alias
  (`Gatehouse.GateAlias`, `priv/mix/gate_alias.exs`); RESHER's `prepush`
  ends with it (RESHER `mix.exs` line 280). A product that forgets it never
  passes the push hook, and `mix gatehouse.githooks` only warns
  (`alias_finding.ex:20`).
- **No key holds the settings.** Two runs of one tree under different
  settings read as the same pass.

Landings pay for this: agents learn to cancel and requeue a stale run
instead of reading a verdict that exists (gates review F13).

## What Changes

- **The runner records one verdict per tree, settings and rung
  (`gates/FR-048`).** Every `mix gatehouse.run <rung>` ends by appending
  one row to `verdicts.jsonl` keyed by the tree it judged, the settings
  fingerprint of `gates/FR-040` and the rung. No alias step records.
- **The push hook reads that store (`gates/FR-049`).** A trunk head
  passes when its tree holds a green verdict of the push rung under the
  current fingerprint, from any worktree of the checkout.
- **Host verdicts sync as rows (`gates/FR-050`).**
  `mix gatehouse.verdicts.sync` copies a seat's rows for trees this
  checkout has, carrying a records patch through the check of
  `coding-loop/FR-389`. The hand-back calls it in place of the import.
- **One store (`gates/FR-051`).** `_build/*.passed` is neither written
  nor read; the per-step skip reads the step key store.

Deleted: `_build/<gate>.passed` and `Gatehouse.Gates.ledger/2`,
`record_commit/3`; `mix gatehouse.passed.record` and `mix
gatehouse.passed.import`; `Gatehouse.PassImport`; `Gatehouse.GateAlias`
and `priv/mix/gate_alias.exs`; `Gatehouse.AliasFinding` and its warning
in `mix gatehouse.githooks`. `mix gatehouse.passed RUNG COMMIT` stays as
the hook's query and reads the store.

Removed requirements: `testing/FR-1191` (the alias step) and
`testing/FR-1111` (the ssh import).

This change supersedes task 3.4 of `derive-gate-records-on-the-proven-tree`,
the recorded-pass rule of `make-the-gates-agree` (`testing/FR-940`, whose
hook query stays and whose store changes) and the record of
`skip-a-precommit-the-tree-already-passed` (`testing/FR-1113`, whose
`precommit` row becomes a row of this store). Those changes get their
notes in the fold change; nothing in them is edited here.

## Non-Goals

- The step key store's key (`testing/FR-1186`). It is defined by the
  check kernel of `rebuild-the-gates-on-one-check-kernel`, which gives
  every step declared inputs; this change only reads it for the
  per-step skip.
- Rung properties such as `record:` and `scope:`. They come from
  `give-every-repository-one-gate-ladder-and-lane-worker`; this change
  records each rung run the ladder defines.
- Where a heavy run executes. `admit-every-gate-run-through-one-seat`
  routes it; this change records what it judged.
- A server-side verdict service. Rows sync over the ssh the hand-back
  already uses.
- The runtime environment in a test pass key
  (`tie-a-recorded-test-pass-to-the-lane-environment`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-048` to `gates/FR-051`; REMOVED
  `testing/FR-1191` and `testing/FR-1111`.

## Impact

- `packages/gatehouse`: `Gatehouse.Verdicts` (the row shape, the lookup by
  tree, settings and rung, the sync), `Gatehouse.Gates` (record at run
  end, the per-step skip, removal of the ledger functions),
  `Mix.Tasks.Gatehouse.Passed`, `Mix.Tasks.Gatehouse.Verdicts.Sync` (new),
  `Gatehouse.Handback.Host`, deletion of `Gatehouse.PassImport`,
  `Gatehouse.AliasFinding`, `Gatehouse.GateAlias`, the two `passed.*` mix
  tasks.
- `packages/gatehouse_openspec`: the `openspec.check` verdict row gains
  `settings` and `rung`.
- Lagrange `ops/lib/mix/tasks/openspec.check.ex`: its row shape.
- No resource, attribute or migration. Old `_build/*.passed` files are
  ignored.

## Consumers

- RESHER: `mix.exs` ends `prepush` with `gatehouse.passed.record prepush`
  so the push hook finds its pass.
  Cost: the alias line goes; `mix prepush` must be `gatehouse.run prepush`
  (the ladder change) for a verdict to be recorded.
  Escape hatch: `mix gatehouse.passed RUNG COMMIT` is the one query, and
  a product's own hook may call it.
- Axonn, Reelsberry: the push hook reads the shared store; a pass from a
  sibling worktree or the loop host counts after a sync.
  Cost: none beyond the pin bump.
  Escape hatch: `mix gatehouse.verdicts.sync --from SEAT` by hand.

## Depends on

- `give-every-repository-one-gate-ladder-and-lane-worker`: the rung names
  a verdict is keyed by, and every repository's gates running through
  `gatehouse.run`, so the runner is the only recorder.
- `admit-every-gate-run-through-one-seat`: the seat a run executed on,
  which a row names, and the routing the hand-back sync follows.
- Through them, `declare-gatehouse-settings-in-one-schema` for the
  settings fingerprint and `rebuild-the-gates-on-one-check-kernel` for the
  step key every step has.
