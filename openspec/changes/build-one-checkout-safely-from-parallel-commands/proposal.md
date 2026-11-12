## Why

Two `mix` commands in one checkout at once can break each other's build.
MEASURED 2026-11-13 (orchestrator): of 41 `mix lagrange.loop rehearse`
runs started 4 at a time in one checkout, 3 crashed with `File.Error`
writing `_build/dev/lib/lagrange_workspace/consolidated/*.beam`; the same
error ended loops on 2026-11-11. MEASURED 2026-11-13 from the loop store
on the loop host: `File.Error` appears in 7 `check` events, 2 `crashed`
and 1 `stopped` event between 2026-11-10 and 2026-11-12, and every one
of them cost a rerun or a restart by hand.

The likely cause is in the root `mix.exs`. Its `deps.loadpaths` alias
(`keep_consolidated/1`, `testing/FR-1053`) renames the shared
`consolidated` directory away for the length of the command and renames
it back afterwards, with no lock. Mix's own compile lock does not cover
the alias, so a second command that loads or writes protocols in that
window finds the directory gone or half-written.

## What Changes

- The root alias moves and restores the consolidation directory only
  under a lock on the build path, so one command at a time does it; the
  others wait and then read a whole directory (`testing/FR-1229`).
- A gate step or loop check that fails with a `File.Error` under a
  `_build/*/consolidated` path ends `environment` and runs once more after
  the lock is free, instead of ending red or crashing the loop
  (`testing/FR-1230`).

## Non-Goals

- Running several heavy runs in one checkout faster: heavy runs still
  take turns (`testing/FR-935`).
- Fixing the Mix behaviour that `testing/FR-1053` works around.
- Other shared directories (`deps/`): `protect-the-dev-machine` owns
  those.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1229`, protocol consolidation takes turns
  per build path, and `testing/FR-1230`, a build race is an environment
  end that runs once more.

## Impact

- `mix.exs`: `keep_consolidated/1` under the lock, graded in lagrange_ops
  by `ops/test/consolidation_lock_test.exs`.
- `packages/gatehouse/lib/gatehouse/`: a build-path lock helper and the
  `environment` signature for a consolidation `File.Error`.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: one rerun of a check
  that ended with that signature.

## Target

`File.Error` under `_build/` in the loop store: 0 per week, from 10 in
three days. 8 parallel `mix lagrange.loop rehearse` runs in one checkout:
0 crashes in 3 tries.
