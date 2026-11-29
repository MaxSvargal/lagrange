## Context

`testing/FR-1332` records each item's start overhead under its
directory and uses ten times its median as the merge floor of
`testing/FR-1331`, at least 10 s and at most 60 s
(`packages/gatehouse/lib/gatehouse/tests/start_overhead.ex:14` to `:16`).
The overhead is computed as wall time less the ExUnit time a lane
printed (`start_overhead.ex:33`). The wall bound of `testing/FR-1243`
is the larger of the predicted total over the mean lanes and the
longest item, times a factor
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:413`); both inputs are
ExUnit predictions only.

## Evidence

Train38 prepush on the gate host, 2026-11-26 (`prepush-train38-1126.log`
in the bridge's directory, the `affected` lines):

| items | lane wall sum | start overhead sum | predicted | wall | bound |
|---|---|---|---|---|---|
| 38 | 3265 s | 1997 s | 1306 s | 274 s | 124 s |

| directory | items | overhead per item | sum |
|---|---|---|---|
| `packages/lagrange_loop` | 25 | 34.2 to 149.9 s | 1713.7 s |
| `lagrange_hosting` (0 tests) | 1 | 78.1 s | 78.1 s |
| `lagrange_observability` (0 tests) | 1 | 77.0 s | 77.0 s |
| `lagrange_kernel` | 1 | 56.8 s | 56.8 s |
| `ops` (4 items), `gatehouse`, `lagrange_host`, `lagrange_gen`, `lagrange_ai`, `lagrange_payments` | 10 | 5.0 to 9.5 s | about 71 s |

The step's own lines: "CPU over wall 14.9 cores, 193 s of idle cores
beside waiting lanes", "most items at once 23, held there by memory",
and 25 "prediction miss" lines, each past a factor of 2, most for a
`lagrange_loop` item predicted at 40 s that ran 82 to 166 s. Five of the
25 `lagrange_loop` items hold one file each (predicted 54 to 81 s). The
two items with 0 tests started a BEAM and a database for nothing.

Train39 (`prepush-train39-1126.log`): 48 items, 1013 s of start
overhead, the step ended `ENVIRONMENT (overload)` after 1074 s.

RESHER (`prepush-rstrain14-1125.log`, `prepush-rstrain13-1125.log`, the
same `testing/FR-1332` lines): five items printed 133.2 to 149.1 s and
125.7 to 153.7 s of start overhead; their lanes ran 236 to 863 s, so
there the overhead is a fifth of an item, not most of it.

## Decisions

**D1. Overhead is part of an item's cost.** A plan that ignores it
splits a directory into items whose overhead is larger than their
tests, and a bound that ignores it is always exceeded (274 s against
124 s). Alternative: raise the bound's factor. Rejected: it hides the
cost instead of planning around it.

**D2. The floor is at least twice the median overhead.** With the 60 s
cap, a directory whose items each start in 60 s or more never merges.
Twice the overhead keeps an item's tests at least half of its wall
time.

**D3. Measure the phases before choosing a fix.** The code cannot tell
whether the BEAM start, the database clone, the helper or CPU waiting
costs the 60 s; the four phase marks are lines a lane already writes
to its log, read the way `exunit_ms/1` reads `Finished in`.

## Risks

- Larger items lengthen the longest item: the bound already takes the
  longest item, and the merge keeps an item at most at the floor.
- A phase mark printed by the kit is read only from lanes of packages
  that use the kit; other lanes record one phase, as today.
