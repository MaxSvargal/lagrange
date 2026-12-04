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

`.gatehouse.exs` has the same flaw. `whole?/2` is true for it too, so a
one-line edit of any section runs every step whole and puts every test
in the affected run. The test closure already keys a test on the `tests:`
section alone (`testing/FR-001`), but `--since` and the step keys still
read the file as one blob. On 2026-12-04 an orchestrator batch added one
`person_markers:` row under `openspec:`: the affected run selected all
2607 test files; the same batch without that row selected 458. The
operator asked (translated) to fix all such files at the system level
rather than split commits around them.

## What Changes

- **`--since` narrows a lock change by entry (`testing/FR-1732`).**
  For each changed entry the run adds the `mix.exs` of each app that
  reaches that dependency, as `Locks` finds them, in place of running
  every step whole. An unreadable lock still runs every step whole.
- **A step key holds the entries its files reach (`testing/FR-1733`).**
  In place of the lock's blob, a keyed step's key holds the lock entries
  of the dependencies reached by the apps of its matched files. A step
  over the whole tree keeps the whole lock.
- **`--since` narrows a settings change by section (`testing/FR-1734`).**
  The run evaluates `.gatehouse.exs` on both sides and compares it
  section by section. For each changed section it adds the source file
  of the module whose schema owns that section
  (`declare-gatehouse-settings-in-one-schema`, `gates/FR-036`), so the
  steps and tests that reach that module run. A change to `tests:` or
  `gates:`, to a section no schema owns, or a file that fails to
  evaluate on either side still runs every step whole, naming the
  reason.
- **A step key holds the sections it reads (`testing/FR-1735`).** In
  place of the `.gatehouse.exs` blob, a keyed step's key holds `tests:`,
  `gates:` and the sections owned by modules its check reaches. A step
  over the whole tree keeps the whole file.
- `whole?/2` no longer counts a lock or `.gatehouse.exs`; the
  configured globals stay whole, since a global is by definition read in
  a way the closure cannot see (`key-tests-over-the-lock-rows-they-reach`
  narrows their test keys).

## Non-Goals

- The affected test run: `testing/FR-1494` already reads by entry.
- The other globals (`config/**`, migrations and the like): they stay
  whole here.
- Per-file narrowing inside a dependency for steps: steps narrow by
  app, tests by file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1732` to `testing/FR-1735`.

## Consumers

- Lagrange: its gates (`.gatehouse.exs`): a dependency bump reruns the
  steps of the apps that use the bumped dependency.
- Axonn, Reelsberry and RESHER: the same in their gates after a
  Lagrange pin bump.

Cost: one shared function in `Locks`, one section diff over the schema
owners, two callers.
Escape hatch: an unreadable lock, revision or settings file, and any
unowned section, falls back to whole.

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
| `.gatehouse.exs` is whole too | `packages/gatehouse/lib/gatehouse/tests/settings.ex:195` to `:196` |
| Test keys already read `tests:` alone | `packages/gatehouse/lib/gatehouse/tests/closure.ex:88` to `:91` (`testing/FR-001`) |
| One `openspec:` row selects every test | 2026-12-04, Lagrange `orch/hotfix-batch-1204` on 5156f5cc5a: `mix gatehouse.affected --since 5156f5cc5a --dry-run` selected 2607 of 2607 files with the row, 458 without |
