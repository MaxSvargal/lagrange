## Why

A product's full suite runs on one core for most of its prepush. The
RESHER prepush of `7956d998` on the loop host (16 cores) printed one
ExUnit result for its `test` lane, "Finished in 3512.4 seconds (1213.5s
async, 2298.9s sync)", and the gate reported "CPU over wall 1.5 cores":
the 2299 s of `async: false` modules ran one after another in one VM.

Gatehouse already partitions a product's suite. RESHER's prepush runs `mix
gatehouse.lanes`, its lane table `ResherGates.TestLanes` marks the `test`
lane `:partitioned`, and each partition gets its own `MIX_TEST_PARTITION`,
database and storage root. The gap is where the count comes from:
`Gatehouse.Tests.Lanes.partitions/1`
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2251`) falls back to the lanes at once of
one CPU reading taken when the step starts, and on a host where loops are
coding that reading is "lanes 1 (cpu-bound ...)". One unit means
`partitioned(lane, 1, _)`: the lane is not split at all, for the whole
run. `spend-a-gates-wall-time-on-its-idle-cores` (`testing/FR-1242`,
`testing/FR-1243`) made lane admission live and gave the affected queue
its own partition pool, but it left this count, which only the full run
(`side_by_side_lanes/2`) uses, on the start reading.

## What Changes

- **A full run's partition count is declared, not read at the start.** The
  count of a `:partitioned` lane is the lane table's `partitions/0`, else
  `GATEHOUSE_TEST_PARTITIONS`, else a new `tests: [partitions:]` setting in
  `.gatehouse.exs` (a positive integer or `:auto`, the default). `:auto` is
  the seat's CPUs over the host's heavy seats, held between 2 and 8. The
  live pool of `testing/FR-1242` still decides how many of them run at once.
- **A partition's cases reach its environment.** Each lane's environment
  carries `GATEHOUSE_LANE_CASES`, equal to the `--max-cases` it starts with,
  so a product sizes its database pool from it instead of pinning the case
  total. A pinned case total is spread over the partitions, not over the
  start reading's lanes.
- **The pool holds lanes at the seat's load ceiling.** No further lane
  starts while the seat's load is at or above the ceiling of
  `testing/FR-1348` (`heavy: [load_per_cpu:]` times the CPUs), compared
  through `Gatehouse.HeavyRun.Seat.over/2` on the five-minute figure as
  `testing/FR-1409` requires; one lane still starts when none runs. The
  ceiling is read, never changed.
- **A full run reports each partition and the merged result.** Every lane
  of a full run prints its totals line as it ends, a partition's with the
  async and sync seconds of its own result line, and each partitioned lane
  ends with one line: partitions, tests and failures summed, the partitions
  stopped before their end, the slowest and the fastest partition. A red
  partition fails the step, as now, and its report names the command that
  reruns that partition alone.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds the declared partition count of a full run, the lane's
  cases in its environment, the load ceiling in lane admission and the
  partition report (`testing/FR-1418` to `testing/FR-1421`).

## Non-Goals

- Making any product test async, or splitting a file.
  `make-tests-fast-by-construction` (`testing/FR-1098`) and the product's
  own changes own that; RESHER's `async: false` count only falls there.
- The affected queue of `mix gatehouse.affected` and of a lane's `mix
  precommit`: its items already take pooled partitions (`testing/FR-1243`).
- A duration-balanced split of a full run. ExUnit's `--partitions` split by
  file stays; design D1 names when to switch.
- Raising or setting any ceiling, seat count, memory reserve or the
  machine cap of `testing/FR-901`.
- A new database hook. Each partition's database comes from
  `MIX_TEST_PARTITION` and the product's own `mix test` alias, as RESHER
  does today; the table's `prepare/2` stays the run-wide hook.
- RESHER's own edits: listed in design.md, "Product side", for a RESHER
  change after the pin moves.

## Impact

- App gatehouse: `Gatehouse.Tests.Lanes` (`partitions/1`, the planned
  cases of a partitioned lane, the lane env, `slot_pool/1` admission, the
  end-of-run report), `Gatehouse.Tests.Settings` (`partitions:`),
  `Gatehouse.Tests.LaneTotals` (a partition's line, printed in a full run),
  `Gatehouse.HeavyRun` (the host's heavy seats), `packages/gatehouse/CHANGELOG.md`.
- Depends on `spend-a-gates-wall-time-on-its-idle-cores`, whose live pool
  (`testing/FR-1242`) admits the partitions this change declares.
- Products get it through their Lagrange pin. A product that pins nothing
  goes from one partition on a busy start to up to 8.

## Consumers

- RESHER: `tools/gates/test_lanes.ex` marks its `test` lane `:partitioned`
  and pins `cases/0` so its pool matches `--max-cases`.
  Cost: one `tests:` key, one env variable per lane.
  Escape hatch: `def partitions, do: 1` in the table, or
  `GATEHOUSE_TEST_PARTITIONS=1`, runs the lane unsplit as before.
- Axonn and Reelsberry: `LagrangeTestKit.Lanes` marks every plain lane
  `:partitioned` and pins nothing, so `:auto` applies.
  Cost: none.
  Escape hatch: as RESHER's, or `tests: [partitions: N]`.

## Metric

On the loop host, a RESHER prepush on the bumped pin runs its `test` lane
in more than one partition and its test step's CPU over wall rises above
4 cores when the start reading is one lane, with no load sample of the
step at or above the seat's ceiling caused by a lane it admitted.
