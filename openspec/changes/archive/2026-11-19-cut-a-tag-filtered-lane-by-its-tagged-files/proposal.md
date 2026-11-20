## Why

A RESHER precommit pinned at Lagrange 22c3a8dbc was red with every real
test passing. RESHER's lane table has a `storage` lane with `--only
storage`, a `:single` lane. The step's queue (`testing/FR-1243`) gave that
lane every selected file of its directory
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1826`) and cut it by file
count and recorded file time, which counts the files' untagged tests too. Items
`storage-r0-1of5` to `4of5` and `storage-r1` held only files with no test
tagged `:storage`; `mix test` exited 1 with "The --only option was given to
"mix test" but no test was executed", and the lane was red.

No requirement says which files a tag-filtered lane takes or what an item
whose filter selects no test is. `testing/FR-1243` and `testing/FR-1304`
describe the cut by time and forbid an item with no file; `testing/FR-936`
covers a tier lane the table holds back, not a base lane with `--only`.

## What Changes

- **The cut reads the tag.** A base lane whose args hold `--only TAG`
  takes only the selected files that can hold a TAG test, read from the
  source without running (`Gatehouse.Tests.OnlyTags`, design D1). A lane
  left with no file is dropped, as a lane with no file already is.
- **An empty filter is green.** An item that names test files, filters
  with `--only`, and that ExUnit ends with exit 1 and its "no test was
  executed" line passes with zero tests (design D2).

## Non-Goals

- Recording which tests carry which tags from a run; the read is static.
- A full-suite lane with `--only` and no file arguments: one that selects no
  test there is still red, since it names a lane that runs nothing at all.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1380` (added).

## Metric

- Affected runs red only by an `--only` item that selected no test: 5 items
  in one RESHER precommit on 2026-11-19; target 0, falsified by one such
  item (`testing/FR-1380/S2`).

## Impact

- gatehouse: `Gatehouse.Tests.OnlyTags` (new), and two calls in
  `Gatehouse.Tests.Lanes`: `affected_lanes/4` and `run_lanes/3`.
- Products: a tag-filtered lane of RESHER (`storage`, `browser`) starts no
  BEAM for files that cannot hold its tests.
