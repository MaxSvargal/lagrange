## Context

`package_surface` (`Ops.Gates`, `Runs.package_surface/0`) runs `Gatehouse.PackageSurface.main/2`: `contexts/2` of the
tree, the per-package check, and, when a package has findings, the same scan of the base tree that
`Gatehouse.Bookkeeping.AtBase.tree/1` extracts under `System.tmp_dir!()` (`testing/FR-1249`). `contexts/2` walks every
consumer root with `globbed/1`, then `SourceRules.walk/2`, which takes its files from the one listing of the repository
git finds from the directory (`testing/FR-1055`): `top/2` climbs to the first directory with a `.git`, and
`listing/1` memoizes `list(top, true)` in the run's ETS memo, so every reader gets its own copy of it.

## Evidence

- Halt dumps of lgoverflow-1218 and lgland-1218 precommits on 178 seats 2, 7, 8 and 10, 2026-12-18: total 8323 to
  8627 MB, processes 5168 to 8026 MB, binary about 320 MB, ets about 375 MB; largest five processes 185 to 243 MB each,
  all `:proc_lib.init_p/5` (Task workers).
- MEASURED 2026-12-18, `lagrange-lane-run lagrange precommit-step:package_surface` of base `23c361ba3ae` on seat 1 of
  178, with a temporary probe sampling `:erlang.memory/0` and `/proc/self/status` every second (not committed):
  - Run 1: unit peak 12212 MB, anon 9598 MB, cpu 836 s, wall 1589 s. Run 2: unit peak 10099 MB, anon 8495 MB, BEAM
    `VmHWM` 10030 MB, cpu 1027 s, wall 2719 s.
  - Through `contexts/2` of the tree and the per-package check the BEAM's `VmHWM` stayed at 1221 MB (total 180 to
    543 MB). Callers' call data, the facts per file and the per-package uses are not the cause.
  - The base pass: the extract took seconds; then about 2100 s in base `contexts/2` at about 600 MB, then bursts to
    total 7597 MB, processes 6820 MB, while the largest processes were 243 MB each in
    `Gatehouse.SourceRules.shared_files/2` and `:ets.select_trap/1`, workers of `globbed/1`'s `Task.async_stream`.
- Cause: `/tmp/.git` on 178 is an empty directory (owner dev4bel, 2026-12-16) that git does not take for a repository.
  `top/2` takes `/tmp` for the base tree's top, `list("/tmp", true)` fails git and falls back to `find /tmp` (10322
  entries at the top level, other lanes' base trees and builds below), the run memoizes that listing, and each of the
  unbounded `globbed/1` workers copies it from ETS into its heap only to find it is not a git listing and list its own
  directory with `find`. The slow `find` of `/tmp` is also where the 2100 s went.
- Ruled out by the numbers above: Callers' `compiled.calls` (in `contexts/2`, under 1.3 GB HWM), `SourceCache.memoized`
  ASTs (facts only are kept; `scan/1` keeps no AST), the per-package `uses` (ets 151 MB, processes 258 MB after the
  check), sub-binaries (binary under 360 MB throughout).
- After, MEASURED 2026-12-18, the same step of this change's tree on seat 4 of 178: unit peak 2072 MB (page cache
  included), anon 1211 MB at the peak, cpu 591 s, wall 762 s, findings as before (`package_surface: passed`). The
  remaining wall is the base pass's cold scans (Non-Goals).

## Goals / Non-Goals

Goals: the step alone under 2 GB peak on a seat, findings unchanged, the ceiling unchanged. Non-goals: a faster base
pass (its files are scanned cold, keyed by content hash, since the base tree has no object ids), the other steps.

## Decisions

- **D1. A `.git` counts as git counts it.** `top/2` takes a directory when its `.git` is a regular file (a worktree's
  gitfile) or a directory holding `HEAD`, and climbs past any other `.git`, as git's discovery does. A tree under a
  stray `.git` is then outside any repository and lists itself with `find`, which is what the old code did after the
  failed listing.
- **D2. One process walks the consumer roots.** `globbed/1` maps the roots in the step's process: each walk is a prefix
  filter over the one listing, so the parallel workers bought nothing but a copy of the listing each.

## Risks / Trade-offs

- [A real repository whose `.git` directory lacks `HEAD`] -> git does not take it either; the walk lists it with
  `find`, as a directory outside a repository.
- [A slower walk of many roots] -> the roots share one listing; their walk is in-memory filtering.

## Forward review

### Related changes

- `record-each-gate-runs-memory-peak-and-cpu-seconds`: its unit peak line is the measurement used here.
- lgbuild-1218 and lgrelax-1218: no branch on `/srv/git/lagrange.git` at the time of writing; no shared file.

### Options

Two-way door: one private predicate and one private function.

### Load and time budget

The base pass no longer runs `find /tmp`; the step's wall time falls with it.

### Complexity

One predicate; one `Task.async_stream` removed.

### Resource bounds

The run's memo holds the listing of the repository the walk is in, or none.

### Recursion and re-entry

None new.

### Failure and degraded mode

A directory with no repository is listed with `find`, as before.

### Security and tenancy

None.

### Public interface

None; private functions only.

### Observability

The seat's unit peak line, `testing/FR-1586`.

### Second and third step

A base tree could carry its object ids (`SourceCache.objects/2`) so its scans hit the portable cache.

### Grounding

`packages/gatehouse/lib/gatehouse/source_rules.ex` (`top/2`, `shared_files/2`, `list/2`),
`packages/gatehouse/lib/gatehouse/package_surface.ex` (`globbed/1`, `base_keys/2`),
`packages/gatehouse/lib/gatehouse/bookkeeping/at_base.ex` (`extract/3`).
