## Why

On 2026-12-18 lane lgoverflow-1218 lost two precommits of Lagrange on the 178 lane-gate seats in `package_surface`:
"this VM holds 8627 MB / 8441 MB, over its ceiling of 8192 MB". The halt dumps name five or more Task workers of 243 MB
each (`:proc_lib.init_p/5`) and 5 to 8 GB of process heap. The owner (2026-12-18, translated): "the package_surface step
took 8.4 to 8.6 GB. That is not adequate; find why memory leaks and how to optimise; maybe we need not raise the
ceiling." The ceiling stays as it is. The step's Task workers start at
`packages/gatehouse/lib/gatehouse/package_surface.ex:545`.

## What Changes

- **`gates/FR-1999`: the package_surface step holds its memory to what the trees it reads hold.** A directory walk
  takes a `.git` for a repository only when git does (a gitfile, or a directory with `HEAD`), so a base tree extracted
  under a `/tmp` that holds a stray empty `.git` no longer lists the whole of `/tmp`; and the step walks its consumer
  roots in its own process, so no root holds its own copy of the run's listing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1999` added.

## Impact

The app gatehouse: `Gatehouse.SourceRules` (the repository-top search of a walk) and `Gatehouse.PackageSurface` (`globbed/1`). Every
scanner that walks a directory outside any repository under a stray `.git` lists that directory alone, with `find`, as
it does outside any repository; the files found are the same.
