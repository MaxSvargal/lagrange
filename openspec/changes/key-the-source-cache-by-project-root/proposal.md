## Why

`mix gatehouse.lane.new` clones `_build` copy-on-write, and the clone
carries `_build/gatehouse_cache/` from the source tree. A scan file is
named by its module and the module's hash, so the clone's file is read in
the new tree; its rows are keyed by absolute paths of the other trees,
which still exist, so `Gatehouse.SourceCache.save/0` keeps them
(`verification/FR-902` drops only rows of files that are gone). Each
clone generation adds its own rows: trees hold 331 to 402 MB of cache,
one `Gatehouse.PackageSurface` file is 161 MB with 18695 rows over many
worktrees. Steps that load a scan whole then pass the precommit memory
ratchet only by luck: `package_surface` peaked at 649 MB against a 582 MB
cap and `registries` at 398 MB against 134 MB, and the lands stopped.

## What Changes

- The name of a scan file also carries a hash of the project root
  (`Gatehouse.Config.root/0`). A file cloned from another tree is never
  read in this one, and its first save removes it as a file of the same
  scan under another hash (`verification/FR-902`).

## Non-Goals

- Keeping the clone's rows: they are keyed by the other tree's paths and
  can never match here.
- Changing `memoized/1`, `memoized/2`, `once/2` or the cache row format.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1181`.

## Impact

- `gatehouse`: `Gatehouse.SourceCache` only (the file name).
- A tree's first run after a clone scans cold, as it already did for every
  row of another tree's path; the cache then holds only this tree's rows.

## Consumers

- `packages/gatehouse/lib/gatehouse/package_surface.ex`, `packages/gatehouse/lib/gatehouse/complexity.ex`, `packages/gatehouse/lib/gatehouse/graph/references.ex` and `ops/lib/layers.ex`, with every other caller of `Gatehouse.SourceCache.fetch/4`: none changes.
  Cost: the first run in a cloned tree builds its scans instead of reading
  the clone's.
  Escape hatch: none needed; the files rebuild on their own.
- Axonn, Reelsberry, RESHER: reach it through their gatehouse pin; same.
  Cost: the same first-run scan in a new tree.
  Escape hatch: none needed.
