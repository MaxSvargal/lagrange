## Why

On 2026-12-07 the 217 Axonn loop of `keep-design-content-and-status-visible`
crashed in `Lagrange.Loop.Warm.seed_slot/4`
(`packages/lagrange_loop/lib/lagrange/loop/warm.ex:331`): the hard link of a
git pack file found a file already at the slot's path, and the copy that
followed could not open that read-only file. A Lagrange slot crashed the same
way on an `ash_sandbox` pack (`## Evidence` in the design). The crash read as
a failure of the change.

## What Changes

- Seeding a slot replaces a file already at a dependency's path, read only
  or not, with the seed's: it removes the file and links again, and copies
  only when the link still fails.

## Impact

`Lagrange.Loop.Warm`. No setting, no data.
