## Why

`stop-the-gates-reporting-green` task 5.1 reproduced a compile race on a cold build. `Ops.Lanes.seed_builds/2` copies a Hex dependency's test build from a sibling package. `boundary.packages` runs it at the moment `packages compile alone` starts compiling `lagrange_engine`, the first package on its list. In run 41374868620 both started at 02:02:10, the copy of the engine's `mime` raised on a file that was gone by then, and the step failed in 4.6 seconds before it compiled anything. A copy that stopped part way would also leave a partial directory that later runs take for a seeded build.

## What Changes

- A build counts as a source only once it holds its `ebin/<dep>.app`, the file a build writes last.
- A copy lands whole by a rename from beside `lib/`, or not at all. A package left without one compiles its own.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: a new requirement, `testing/FR-934`.

## Impact

- `ops/lib/lanes.ex`, `ops/test/seed_builds_test.exs`.
