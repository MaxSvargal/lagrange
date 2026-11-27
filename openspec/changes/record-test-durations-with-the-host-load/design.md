## Context

`Gatehouse.Tests.Store.record_duration/4` keeps the last five samples of a
row (one file per test and tier beside the passes store) and
`durations/2` returns their median. Samples are integers (ms), a map for
the `:tests` tier, or a `{base, predicted, actual}` tuple for a
`:prediction` row. `Gatehouse.Tests.Recorder.record_times/4` writes the
`:plain` or `:machine_global` row of each passing file, and the per-test
`:tests` row, from inside the test VM; `Gatehouse.Tests.Lanes` writes the
`:lane` row and, through `Gatehouse.Tests.Prediction.record/5`, the
`:prediction` row from the runner VM. Nothing records the load, although
`Gatehouse.HeavyRun.Seat.load/0` (one-minute load, with the
`GATEHOUSE_LOADAVG` and `:loadavg` seams) and `Seat.cpus/0` (online CPUs
under the cgroup) already read it on both hosts.

## Evidence

- dev1 `prepush-939c62e1.log` line 1379: "97 items, 77035 s predicted,
  about 41404 s of wall time on 16 lanes"; the step ran 3,307 s at 2.8
  cores over wall. `prepush-7ae68a9f.log` line 1314: "36 items, 5947 s
  predicted, about 531 s of wall time on 16 lanes"; ran 1,573 s at 6.2
  cores. `e0c8f1dd`: 1,577,538 s predicted, 4,561 s wall (prepush profile
  of 2026-11-18, section 1).
- Mac store (5,173 files): `loop_host_prepush_test` 552 s against 189 s on
  dev1 in `7ae68a9f`; `loop_host_checkouts_test` 482 s against 151 s.
- Mac heavy queue on 2026-11-17 ran beside other lanes at loads of 30 to
  60 on 14 cores (measurements rows 92 and 94).

- MEASURED 2026-11-23 on 130.17.17.61, read only: the load inflation is
  the same for gate steps as for tests. In
  `/home/dev1/loops/lagrange/.git/gatehouse/events.jsonl` (`gate_step`,
  precommit, passed or warned, since 2026-11-15, buckets by `load_max` on
  16 cores), the median seconds below load 16 and at load 60 or more were:
  `text` 39 and 282 (n 28 and 43), `gettext` 125 and 752,
  `boundary.packages` 61 and 627, `tree_guards` 14 and 147,
  `source_rules` 216 and 1,580, `quarantine` 13 and 142, `deps.unlock` 4
  and 19. The median `load_max` of all 62,977 step rows was 32 and the p90
  was 57, so most stored figures are inflated by 2 to 4 times.
- MEASURED 2026-11-23, dev1 duration store
  `/home/dev1/loops/lagrange/.git/lagrange-test-durations` (5,559 files,
  read with `binary_to_term`): 10,398 tests, 23,452 s in all. The `boot`
  rows already vary by 10 times per package from host load alone:
  `packages/lagrange_observability` 251, 139, 24, 73 and 100 s;
  `packages/lagrange_loop` 52, 24, 20, 15 and 16 s.

## Goals / Non-Goals

**Goals:** a typical time that does not move with the host's load, and a
printed plan that does.

**Non-Goals:** those of the proposal; per-test CPU accounting.

## Decisions

**D1. Divide by load over CPUs, floored at 1.** Wall time of CPU-bound
work on an oversubscribed host grows roughly with runnable work over
cores; under one load per CPU it does not shrink. Alternatives: CPU time
per file from the test VM (`:erlang.statistics(:runtime)` is per VM, not
per file, and the slow files spend their time in child OS processes), or
dropping samples above a load (loses every sample of a busy seat). The
factor is the cheapest honest correction.

**D2. Read at the sample's end.** The one-minute load trails by about a
minute, close to a file's own length for the files that matter; the mean
of a start and an end reading doubles the reads for little gain.

**D3. Sample shape `{:at_load, value, factor}`.** `value` is the raw
time (an integer, or the `:tests` map, or the prediction tuple's actual);
the factor is a float. `typical/1` divides before the median. An older
reader meets an unknown term and skips the sample, as `samples/1` already
does for any shape it does not match.

**D4. Factored samples retire unfactored ones.** Without this the
poisoned rows of today would need five fresh runs to clear. With it, one
run clears every row it touches, and an untouched row keeps its old
value, no worse than today.

**D5. The plan line scales back up.** The cut, the share and the pole
order use the typical times (relative values). Only the printed wall and
the `testing/FR-1243` bound multiply by the factor read at the step's
start, so the line means what the reader expects on that host.

## Risks / Trade-offs

- [I/O-bound tests do not slow with CPU load] -> their typical time reads
  low on a loaded host; the result is a smaller item, never a wrong
  verdict, and the miss line of `testing/FR-1244` names it.
- [A load spike after a file ends] -> one sample in five; the median
  absorbs it.
- [The test VM cannot read the seat's CPUs under a cgroup] -> `Seat.cpus/0`
  already reads `cpu.max`; with no reading the factor is 1 (S3).

## Reuse record

- `Gatehouse.HeavyRun.Seat.load/0` and `cpus/0`: reused for the factor,
  with their seams for tests.
- `Gatehouse.Tests.Store`: extended (one sample shape), not replaced.
- `Gatehouse.Tests.Prediction`: `ratio/2` reads the normalised actual.
- `Mix.Tasks.Gatehouse.Durations`: extended with columns and `--loaded`.
- `Gatehouse.Tests.Load` (`mix gatehouse.flake`): considered; it creates
  load, it does not read it.

## Forward review

### Related changes

- `spend-a-gates-wall-time-on-its-idle-cores` (`testing/FR-1244`,
  extended) and `bound-the-prepush-plan-and-stop-it-at-the-first-red`
  (`testing/FR-1303`, its bound now reads normalised samples).
- `start-the-long-poles-first` (composes: its order reads these times).
- `route-heavy-runs-to-the-seat-that-finishes-first` (adjacent: its seat
  history could use the same factor; not changed here).
- `judge-tests-by-work-not-host-speed` (adjacent: tests that assert on
  time; not changed).

### Options

Two-way door: one sample shape that old readers skip; removing the factor
leaves raw times as today.

### Load and time budget

One load read per file end (a `/proc/loadavg` read or one `sysctl`),
about 0.1 ms on Linux and 3 ms on the Mac, for about 1,700 files per full
run: under 6 s of CPU spread over the run on the Mac, under 1 s on dev1.

### Complexity

O(samples) per row, five per row, about 5,200 rows today.

### Resource bounds

No process or file added; each row file grows by one float per sample.

### Recursion and re-entry

None.

### Failure and degraded mode

An unreadable load is factor 1 (`testing/FR-1361/S3`): the store behaves
as today.

### Security and tenancy

n/a: no secret, tenant or trust boundary.

### Public interface

`mix gatehouse.durations` gains columns and `--loaded`; the start line
names the factor. The store files change shape compatibly (D3).

### Observability

The start line's predicted wall against the step's actual wall; `mix
gatehouse.durations --loaded` going to zero rows.

### Second and third step

Honest per-test times let a long file be cut by its tests
(`schedule-gate-work-by-measured-cost`, `testing/FR-1220`) and let the
seat router compare seats on work, not on wall.

### Grounding

`packages/gatehouse/lib/gatehouse/tests/{store,recorder,lanes,prediction}.ex`,
`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex`,
`packages/gatehouse/lib/mix/tasks/gatehouse.durations.ex`; dev1 logs
`prepush-939c62e1.log` and `prepush-7ae68a9f.log`.
