## Why

Raising the RESHER pin of Lagrange to 3bd1bf0846 turned RESHER's `main` red
with 2424 findings of `mix gatehouse.openspec.check`, none from new work: 669
proposed contract, 608 unlinked, 577 scr status (mostly archived SCRs without
`## Decision`), 219 archived scenarios, 143 unbacked dependency, 139 person
files and 64 change metadata. Every one was in history or in debt the pin
raise did not write (see design.md, Evidence, and
`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.check.ex`). A new rule must never make a consumer's `main` red in one
pin step, and nobody should rewrite history to please a linter. The owner's
best practice (2026-12-18): clean as you code, a baseline with a ratchet, and
immutable history.

## What Changes

- `openspec/changes/archive/` is frozen: no check reports a finding there,
  except where the diff touches it (the archive move itself).
- `mix gatehouse.openspec.check` judges the diff by default: with `--base
  REF` (default `Gatehouse.Base.ref/1`, the merge-base with its upstream) a
  finding blocks only in a file the diff touches or in a change whose files
  it touches; the rest prints as one count per check.
  `mix gatehouse.openspec.tree_check SHA`, which the trunk `pre-push` and
  `mix gatehouse.hotfix.land` run, scopes its status findings the same way.
- `--all` sweeps the whole tree and blocks only when a check's count rises
  over its row in the committed `openspec/check.baseline`, or a check has no
  row; a fall rewrites the file. `--baseline` writes it. The
  `{:openspec, Gatehouse.OpenSpec}` gate step is that sweep.
- An `unlinked` finding (a scenario without a test) is coverage debt: in the
  diff it blocks only for a scenario the diff adds.
- Rollout: a new check enters with its baseline row in the Lagrange commit
  that adds it; a consumer's pin raise runs `--baseline`. An ops test fails
  Lagrange's precommit when the registry holds a check with no row.

## Capabilities

### Modified Capabilities

- `verification` adds `verification/FR-9200`, what the OpenSpec check judges.

## Impact

`gatehouse_openspec`: new `Gatehouse.OpenSpec.Scope`, `mix
gatehouse.openspec.check` (`--base`, `--all`, `--baseline`), `mix
gatehouse.openspec.tree_check` (`--base`, `--all`), `Gatehouse.OpenSpec.findings/1`.
`gatehouse`: `Gatehouse.HotfixLand` passes its base to the tree check.
Lagrange gains `openspec/check.baseline`. A check's level stays its `blocking?/0`; the refusal register of
`block-only-what-protects-and-warn-the-rest` classes Lagrange's gate steps and
needs no second register here.
