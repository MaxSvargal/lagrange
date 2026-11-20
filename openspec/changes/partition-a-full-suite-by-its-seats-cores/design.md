## Context

`mix gatehouse.lanes` with no arguments (a product's prepush) builds its
lanes through `Gatehouse.Tests.Lanes.side_by_side_lanes/2`. A lane the
table marks `:partitioned` becomes `partitions(table)` lanes, each with
`--partitions N` and `MIX_TEST_PARTITION`; a `:serial` lane becomes one
and a half times that; `:single` stays one. `partitions/1` is the table's
`partitions/0`, else `GATEHOUSE_TEST_PARTITIONS`, else `at_once(table)`,
the units `Gatehouse.Budget.plan/2` took from one reading of idle cores,
memory, disk and Docker when the step started (`testing/FR-901`), cached
for the run.

`testing/FR-1242` made the pool behind those lanes live: unpinned, it
admits a lane while idle cores stay above the headroom and memory covers
the lane, capped by the machine's slots, and sizes a `:sized` lane's
`--max-cases` at its start. It did not touch the count of lanes the full
run builds. So on a host where loops are coding, the start reading gives
1 unit, `partitioned(lane, 1, _)` returns the lane unsplit, and the live
pool has one lane to admit. That is the RESHER prepush of `7956d998`: one
ExUnit result line, 2299 s of its 3512 s in sync modules, 1.5 cores over
wall on a 16-core host.

RESHER's lane table `ResherGates.TestLanes` (`tools/gates/test_lanes.ex`)
pins `cases/0` so its Repo pool, read from `config/test_database.exs`,
matches the lane's `--max-cases`. A pinned case total switches off the
start-time resize (`resize/3` keeps a pinned value), and the planned
cases are the total over the start reading's units, not over the
partitions. Each partition's database already comes from
`MIX_TEST_PARTITION` in its `config/test_database.exs`, created and
migrated by its own `mix test` alias.

The full run holds the product's heavy seat for its whole wall
(`lanes_main` runs inside `Gatehouse.HeavyRun.hold/2`), and the heavy
queue admits that run only under the seat's load ceiling
(`testing/FR-1348`, compared on the five-minute figure per
`testing/FR-1409`). Inside the run, nothing reads the ceiling again.

`Gatehouse.Tests.LaneTotals.print/7` (`testing/FR-1291`) prints a lane's
totals only when the gate is `"prepush"`, and a product's `mix
gatehouse.lanes` passes no gate, so a RESHER prepush prints no lane line.
Its module counts are the files of the lane's directory, not of a
partition.

## Goals / Non-Goals

**Goals:**

- A full run's partitioned lane is split by a count the product declares
  or `:auto` derives from the seat, never by the start reading.
- A lane's environment names the cases it starts with, so a product can
  size its database pool without pinning a case total.
- The live pool stops admitting lanes at the seat's load ceiling.
- The log of a full run shows each partition, the merged lane and how to
  rerun a red partition.

**Non-Goals:**

- Making product tests async or splitting files.
- Changing the affected queue (`testing/FR-1243`) or lane gates: their
  items already take pooled partitions.
- A duration-balanced split of a full run.
- Any change to a ceiling, a seat count, the memory reserve or the
  machine's slots.
- A new database hook.

## Decisions

### D1: the full run's count is declared, with `:auto` from the seat's CPUs over the host's seats

`side_by_side_lanes/2` takes its count from a new
`full_run_partitions/1`: the table's `partitions/0`, else
`GATEHOUSE_TEST_PARTITIONS`, else `tests: [partitions:]`, else `:auto`.
`:auto` is `clamp(div(Seat.cpus(), host_seats), 2, 8)`, where
`host_seats` is the length of `Gatehouse.HeavyRun.Records.host_seats/0` when
`GATEHOUSE_HOST_HEAVY_RUNS` names a count, else
`Gatehouse.HeavyRun.count/0`, at least 1.

- The count must be fixed when the lanes are built: ExUnit's
  `--partitions N` splits files by `N`, so it cannot follow the load. How
  many of the N run at once stays the live pool's job (`testing/FR-1242`),
  which already reacts to load; building more partitions than can run at
  once costs only queue entries.
- CPUs over host seats is the share each concurrent heavy run would get if
  all seats were taken, so N partitions of every product together do not
  outnumber the cores by more than the pool's cap allows.
- At least 2: a busy start no longer leaves the serial tail on one VM, and
  2 partitions never run at once when the pool admits one. At most 8:
  each partition compiles its check, starts a VM and opens its own
  database; RESHER's about 120 sync files over 8 partitions leave about 15
  each, and past that the per-partition start cost and database count grow
  for less gain.
- The serial lane keeps `serial_partitions/1` (one and a half times).
- `partitions/1` keeps its current meaning for `affected_lanes/4`, which
  uses it only to bound the machine-global bucket at 2 partitions; moving
  it to the new count would change the affected path, a non-goal.
- `partitions:` is an unkeyed setting (`@unkeyed` in
  `Gatehouse.Tests.Settings`): the count changes how files are spread, not
  which tests run, so a pass recorded under 4 partitions holds under 8.

Rejected: converting the full run to the duration queue of
`testing/FR-1243` with pooled partitions per directory. It balances by
duration and would end the start-reading count too, but it rebuilds the
full path (lane names, rerun, records, the serial lane) in one step.
Recommended as the second step once this change's measurement shows the
slowest partition far above the mean (D5, "Second and third step").
Rejected: `Gatehouse.HeavyRun.machine_slots/0` as the count. It is the
host's cap for all runs, so two products on one host would each build 16.
Rejected: re-reading idle cores at build time. A reading is still one
moment, which is the fault this change removes.

### D2: `GATEHOUSE_LANE_CASES` carries the cases a lane starts with

`run_lanes` puts `GATEHOUSE_LANE_CASES` into a lane's environment after
`resize/3`, equal to the `--max-cases` of the command it runs. When the
table pins a case total, a partitioned lane's planned cases are
`max(div(total, count), 1)` per partition. A product reads the variable
where its Repo pool is configured (RESHER: `config/test_database.exs`) and
can stop pinning `cases/0`, so `testing/FR-1242` sizes its lanes at start.

Rejected: the product reading `--max-cases` from `ExUnit.configuration/0`.
The Repo's pool size is read when the application starts, before
`test_helper.exs`, so the argument arrives too late; config reads the
environment. Rejected: one database connection count from the table. It
is the pin this change lets the product drop.

When `fix-two-gate-holes-found-on-1119` lands `Gatehouse.Tests.CallerEnv`
(`testing/FR-1404`), `GATEHOUSE_LANE_CASES` is one of the gate's own
variables and goes into its kept list; `testing/FR-1404/S3` fails if it
is missing, which is the enforcement.

### D3: the pool reads the seat's ceiling through `Seat.over/2`

`slot_pool/1` gains a `load:` option, a function returning
`Gatehouse.HeavyRun.Seat.over(Seat.loads(), Seat.ceiling(root))` (nil
under the ceiling). `admit/1` checks it before admitting any lane while
`state.held` is not empty; a non-nil reason holds the queue, is kept as
`held_by: {:load_ceiling, reason}` and is printed by the existing progress
line, and the existing `recheck:` timer (2 s) asks again. With no lane
held, the first waiting lane is admitted whatever the load, so a run
always progresses. The check applies to the pinned pool (`units:`) too: a
pinned lane count is a most, not a promise over the host's ceiling.

- The five-minute figure, not the one-minute one, because
  `testing/FR-1409` makes it the figure of every comparison with the
  ceiling; the heavy queue that admitted this run read the same number.
- The pool calls only readers; nothing in it writes `heavy:`, an
  environment variable or a seat file. Enforcement: `testing/FR-1420/S1`
  reads the ceiling after the hold and asserts it is unchanged, and the
  pool's module holds no call to a setter (checked by the test's source
  scan of `slot_pool` for `put_env` and `Config.put`).

Rejected: holding at a lower bar than the ceiling (for example the ceiling
less one core per running lane). It would hold lanes the heavy queue would
admit and needs a second figure to tune. Rejected: stopping running lanes
over the ceiling. A stopped partition reruns from the start, which costs
more load than it saves.

### D4: every full run prints its lanes and the merged partitioned lane

`LaneTotals.print/7` gains a clause for a full run whatever the gate
(`run_lanes` passes `full: true`); the `"prepush"` clause of
`testing/FR-1291` is unchanged. A partition's line counts the files of its
own partition, by the rule `Mix.Tasks.Test` uses for `--partitions`
(`:erlang.phash2/2` of the file's path relative to the app, compared with
`MIX_TEST_PARTITION` less 1), and appends `(async A s, sync S s)` parsed
from `Finished in X seconds (A async, S sync)`. The fixture test of
`testing/FR-1421/S1` has each test write its file name, so the rule is
checked against what ExUnit ran, not against a copy of it.

When the last partition of a lane ends or is stopped, one line:
`lane test: 8 partitions, T tests, F failures, K stopped, sum W s,
slowest test-3of8 X s, fastest test-6of8 Y s`. A red partition already
fails the step and stops the others unless `keep_going`; the report of
`testing/FR-1302` gains `rerun: MIX_TEST_PARTITION=2 mix test
--partitions 8` (in the lane's directory) beside its existing names.

Rejected: a merged ExUnit-style result line. ExUnit's own lines stay the
authority per partition; a sum styled like one would read as a real run.

### D5: the measurement decides the second step

Task 4.1 runs a RESHER prepush on the loop host before and after, with the
start reading at 1 lane, and records the test step's wall, CPU over wall,
the per-partition walls and the highest load sample against the ceiling
(`MEASURED <date>`, `docs/agents/measurements.md`). If the slowest
partition exceeds twice the mean, the duration queue of D1's rejected
option becomes the next change.

## Product side

RESHER, after its Lagrange pin moves past this change:

1. `config/test_database.exs`: read the Repo's `pool_size` from
   `GATEHOUSE_LANE_CASES` (fallback to the current figure), then remove
   `cases/0` from `ResherGates.TestLanes`, so the live pool sizes each
   partition.
2. Optionally `tests: [partitions: N]` in `.gatehouse.exs`; `:auto` gives
   8 on the 16-core loop host with 1 or 2 heavy seats.
3. Keep the per-partition `ecto.create` and `ecto.migrate` of its `mix
   test` alias; with 8 partitions, 8 test databases exist on the host.
4. Keep converting `async: false` files under `testing/FR-1098`: the
   slowest partition is bounded by its share of the sync files.

Until then, `def partitions, do: 8` in `ResherGates.TestLanes` or
`GATEHOUSE_TEST_PARTITIONS=8` in the prepush environment splits the lane
today; the planned cases are then the pinned total over the start
reading's units, which D2 corrects.

## Risks / Trade-offs

- [Eight partitions of a product each create and migrate a database at
  their start] - Mitigation: the per-partition databases persist between
  runs, so after the first run only migrations run. The count is capped at
  8 and the product can declare less.
- [A five-minute figure lags a burst, so the pool may hold for a few
  minutes after the load falls] - Accepted: the same lag holds the heavy
  queue, and one lane always runs.
- [Partitions by file hash are unbalanced when one file dominates] -
  Mitigation: the merged line names the slowest partition; D5 decides the
  duration queue.
- [`GATEHOUSE_LANE_CASES` becomes an interface products depend on] -
  Mitigation: documented in the `tests:` section of the Gatehouse moduledoc
  and `CHANGELOG.md`; it is set for every lane, so a product never sees it
  missing under Gatehouse.
- [Copying ExUnit's partition rule may drift with Elixir] - Mitigation:
  the fixture test checks it against a real run; a drift fails
  `testing/FR-1421/S1`, and only the report's file counts are affected.

## Migration Plan

None for data. A product's next pin bump picks it up; `partitions: 1` or
`def partitions, do: 1` returns to an unsplit lane.

## Open Questions

- Count bounds 2 and 8, or follow `machine_slots`? Recommended and
  resolved: 2 and 8 (D1).
- Apply the load ceiling to a pinned `at_once` pool? Recommended and
  resolved: yes (D3).
- One-minute or five-minute figure for the pool? Recommended and
  resolved: five-minute, as `testing/FR-1409` requires (D3).
- Should `partitions:` key the pass digest? Recommended and resolved: no,
  unkeyed (D1).
- Should the affected path take the new count? Recommended and resolved:
  no; it keeps `partitions/1` (D1).
- Print lane lines in every full run, or only under a prepush gate?
  Recommended and resolved: every full run (D4).

### Reuse record

- `Gatehouse.Tests.Lanes.partitioned/3`, `serial_partitions/1`,
  `take_partition/4` and the partition pool: reused unchanged; only the
  count fed to them changes.
- `slot_pool/1`, its `recheck:` timer, `held_by` and progress line
  (`testing/FR-1242`): reused; one more holding reason.
- `Gatehouse.HeavyRun.Seat.cpus/0`, `loads/0`, `ceiling/1` and `over/2`
  (`testing/FR-1348`, `testing/FR-1409`): reused as readers.
- `Gatehouse.HeavyRun.Records.host_seats/0` and `Gatehouse.HeavyRun.count/0`:
  reused for `:auto`.
- `Gatehouse.Tests.LaneTotals` (`testing/FR-1291`): extended with a full-run
  clause; its result regex reused.
- `resize/3` and `sized_cases/1`: reused; the env variable is set from
  their result.
- `Gatehouse.Tests.Settings` `@unkeyed`: reused for `partitions:`.
- The red-lane report of `testing/FR-1302`: extended by one rerun line.

## Forward review

### Related changes

- `spend-a-gates-wall-time-on-its-idle-cores` (approved, 13 of 14 tasks):
  live admission `testing/FR-1242` and the affected queue
  `testing/FR-1243`; this change feeds the full run's pool more lanes and
  leaves the queue alone. Its design's "one lane means no partitions"
  holds for the affected path only after this change.
- `run-the-sync-test-modules-async-and-split-the-long-poles` (approved):
  converts Lagrange's own sync modules; complementary, no shared code.
- `run-small-test-items-of-a-directory-in-one-beam` (approved): merges
  items of the affected queue; not touched.
- `make-tests-fast-by-construction` (approved, 12 of 23 tasks): async by default and
  the time ratchet (`testing/FR-1098`, `testing/FR-1102`); lowers what
  each partition carries.
- `spend-the-prepush-on-what-changed` (approved, 8 of 12 tasks): `testing/FR-1291`,
  whose prepush lane line this change prints in every full run too.
- `admit-a-starved-heavy-run-within-a-bound` (approved): the ceiling and
  its five-minute figure (`testing/FR-1348`, `testing/FR-1409`), read here.
- `fix-two-gate-holes-found-on-1119` (approved): `testing/FR-1404`'s kept
  list takes `GATEHOUSE_LANE_CASES` (D2).
- Archived `bound-the-gate-and-test-load` (`testing/FR-901`) and
  `build-one-checkout-safely-from-parallel-commands` (`testing/FR-1229`,
  one compile per directory for all partitions): unchanged.

### Options

Two-way door. Declared count with `:auto` (chosen), duration queue for
the full run (second step), machine slots as the count (rejected). Every
choice is behind one setting and one env variable a product can pin back
to 1.

### Load and time budget

No new process. Building the lanes adds one settings read and one CPU
count. The pool adds one `/proc/loadavg` read per admission attempt (at
most one per 2 s recheck and one per take or give). The report reads the
lane's file list once per partition. RESHER's expected gain, from the
measured 1213 s async plus 2299 s sync on one VM: with 8 partitions and
at least 4 admitted, the sync part falls toward a quarter or less; not
measured until task 4.1.

### Complexity

Count: constant. Pool admission: one comparison more per attempt. Report:
linear in the lane's test files per partition.

### Resource bounds

At most 8 partitions per partitioned lane (12 for the serial lane), each
admitted by the existing pool under the machine's slots, memory reserve
and now the load ceiling. One database per partition, persisting.

### Recursion and re-entry

None. The pool admits; it starts no run and calls no gate.

### Failure and degraded mode

An unreadable load (`over/2` gets nil figures) holds nothing: the pool
behaves as today. An unreadable CPU count gives `Seat.cpus/0`'s fallback
of the VM's schedulers. A report line that cannot parse a result line
prints `0 tests` and omits the seconds, as `LaneTotals` does today. A bad
`partitions:` value fails the settings read with its name and value.

### Security and tenancy

No secret is read or printed. The env variable is a number. Partition
databases stay per product, named by the product's own config.

### Public interface

New `tests: [partitions: pos_integer() | :auto]` key; new lane variable
`GATEHOUSE_LANE_CASES`; new `Gatehouse.Tests.Lanes.full_run_partitions/1`;
`slot_pool/1` option `load:` (internal, `@doc false`). `partitions/1` and
the table's `partitions/0` keep their meaning.

### Observability

The progress line names the load ceiling when it holds the queue. Each
full run prints a line per lane and per partition and one merged line per
partitioned lane; a red partition's report carries its rerun command.
The step's existing "CPU over wall" line shows the effect.

### Second and third step

Second: the full run moves to the duration queue of `testing/FR-1243`
when task 4.1 shows a slowest partition above twice the mean. Third: the
heavy queue sizes a full run's partitions from the seats it leaves free,
once more than one product shares a host's seats regularly.

### Grounding

Read on `origin/main` at `a3afd98a1`:
`packages/gatehouse/lib/gatehouse/tests/lanes.ex` (`budget/1`,
`partitions/1`, `side_by_side_lanes/2`, `partitioned/3`, `run_lanes`,
`pool_opts/2`, `slot_pool/1`, `affected_lanes/4`),
`packages/gatehouse/lib/gatehouse/budget.ex`,
`packages/gatehouse/lib/gatehouse/heavy_run.ex`,
`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex`,
`packages/gatehouse/lib/gatehouse/heavy_run/records.ex`,
`packages/gatehouse/lib/gatehouse/tests/settings.ex`,
`packages/gatehouse/lib/gatehouse/tests/lane_totals.ex`,
`packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex`. RESHER at
`7956d998`: `.gatehouse.exs`, `tools/gates/test_lanes.ex`, `mix.exs`,
`config/test_database.exs`.
