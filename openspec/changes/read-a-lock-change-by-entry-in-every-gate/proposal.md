## Why

`testing/FR-1494` says `mix.lock` is not a global of the affected run:
the run compares the two locks and selects by the entries that changed,
through `Gatehouse.Tests.Locks.seeds/3`. Two other readers of a change
still treat any `mix.lock` change as a change to everything, through
`Gatehouse.Tests.Settings.whole?/2`, which is true for every lock
(`packages/gatehouse/lib/gatehouse/tests/settings.ex:196`):

- `--since` runs (`Gatehouse.Gates.since_paths/2`): one bumped entry
  makes every step run whole, with "mix.lock changed".
- Step keys (`Gatehouse.StepKey.keys/4`): the lock's blob joins every
  keyed step's key, so one bumped entry misses every cached step pass.

A Lagrange pin bump, a dependency advisory patch or the weekly refresh
(standing permission 15) changes one or two entries, and today reruns
every step of every package for it.

## What Changes

- **`--since` narrows a lock change by entry (`testing/FR-1732`).**
  For each changed entry the run adds the `mix.exs` of each app that
  reaches that dependency, as `Locks` finds them, in place of running
  every step whole. An unreadable lock still runs every step whole.
- **A step key holds the entries its files reach (`testing/FR-1733`).**
  In place of the lock's blob, a keyed step's key holds the lock entries
  of the dependencies reached by the apps of its matched files. A step
  over the whole tree keeps the whole lock.
- `whole?/2` no longer counts a lock; `.gatehouse.exs` and the
  configured globals stay whole.

## Non-Goals

- The affected test run: `testing/FR-1494` already reads by entry.
- Per-file narrowing inside a dependency for steps: steps narrow by
  app, tests by file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1732`, `testing/FR-1733`.

## Consumers

- Lagrange: its gates (`.gatehouse.exs`): a dependency bump reruns the
  steps of the apps that use the bumped dependency.
- Axonn, Reelsberry and RESHER: the same in their gates after a
  Lagrange pin bump.

Cost: one shared function in `Locks`, two callers.
Escape hatch: an unreadable lock or revision falls back to whole.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/settings.ex`,
  `packages/gatehouse/lib/gatehouse/tests/locks.ex`,
  `packages/gatehouse/lib/gatehouse/gates.ex`,
  `packages/gatehouse/lib/gatehouse/step_key.ex`.

## Evidence

Read on Lagrange 46282fbd4c, 2026-12-03.

| What | Where |
|---|---|
| `whole?/2` counts every lock | `packages/gatehouse/lib/gatehouse/tests/settings.ex:193` to `:196` |
| `--since` runs whole on it | `packages/gatehouse/lib/gatehouse/gates.ex:1356` to `:1358` |
| Step keys take the lock blob | `packages/gatehouse/lib/gatehouse/step_key.ex:47`, `:138` to `:146` |
| The affected run reads by entry | `packages/gatehouse/lib/gatehouse/tests/locks.ex:23` to `:58`, called at `packages/gatehouse/lib/gatehouse/tests/closure.ex:482` |
| Apps reaching a dependency | `packages/gatehouse/lib/gatehouse/tests/locks.ex:350` to `:365` |
| The requirement it follows | `openspec/specs/testing/spec.md:2604` (`testing/FR-1494`) |
