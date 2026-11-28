## Context

`Gatehouse.Tests.Lanes.run/3` starts lanes through a slot pool. Under the
stop rule (`testing/FR-1073`) the first failed lane sets the stop: no lane
starts after it, and waiting lanes are withdrawn (`testing/FR-1328`). When
the last running lane ends, `retry_failures/5` reruns each failed lane's
named tests alone, in failure order (`testing/FR-1302`). A test that fails
in a rerun gives `{:fails_alone, _, _}`. When every rerun passes, the
held-back lanes run in a second, recursive pass
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex:757-776`, `compile:
false, compile_lanes: :built`). A lane with no named failed tests, or with
more than 10, is not rerun alone.

The progress line (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:499`) prints "running: ...; waiting: ...; N
idle cores (M owed)". It does not say why a lane waits. The pool's
`room/3` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:2106`) admits the first lane at once when none is
held, so a wait with "running: none" comes from before admission: the
selection, the shared build compile, a lane directory compile
(`stop-unstartable-test-lanes-and-compile-each-directory-once`) or a build
writer the suites wait on (`testing/FR-1363`, draft
`shorten-the-writer-chain-before-the-suites`).

## Evidence

MEASURED 2026-11-20, dev1 `~/loops/logs/prepush-*.log`, the 60 newest
(read only):

| run | failed test that passed alone | second pass wall (estimated) | idle cores in the drain |
|---|---|---|---|
| cc96d169 | `operator_permissions_test.exs:67` | 242 s | 9 at 244 s, 14 at 182 s of the second pass |
| b3ea9d09 | `package_test_loads_test.exs:55` (in 3 logs) | 423 s | not read |
| da3592af | 5 `ops` tests of one lane | 681 s | not read |
| f5bd96f0 | `suites_wait_test.exs:202` | 302 s | not read |

The second pass ran its held lanes with a "CPU over wall 6.4 cores, 254 s
of idle cores beside waiting lanes" (`cc96d169`). The wall of the held
lanes is needed in any case. What this change saves is the drain: the time
from the first failure to the last running lane's end, while nothing new
starts. Task 1.1 measures that drain per run.

`74a37b01`: 87 of 1854 files selected, 4 items, 0 s predicted, `affected`
588 s; "running: none; waiting: 4 lanes" at 65 s and at 125 s, first
lanes running at 185 s; start overheads 20.6, 21.8, 26.9 and 49.5 s. The
4 lanes then ran 0 tests (exclusions) except 4 `gateway_wire` tests.

## Goals / Non-Goals

**Goals:** a failure that passes alone does not idle the pool; the time
before the first lane is named by phase.

**Non-Goals:** those of the proposal.

## Decisions

**D1. Rerun alone at once, in a slot, and pause admission.** When a lane
ends failed with 1 to 10 named tests and the stop rule applies, the runner
pauses admission (the pool's pause that `testing/FR-1328` uses to
withdraw, without the withdrawal) and runs `retry_failures/5` for that
lane at once, holding one slot of the pool. Running lanes go on. A second
lane that fails during the rerun queues its own rerun behind the first,
in failure order, as `testing/FR-1302` orders them. Alternative: run the
rerun outside the pool. Rejected: under load the pool's cores are the
cores the rerun needs, and an unaccounted BEAM is what the load ceiling
counts against.

**D2. All pass: resume in the same pass.** When every queued rerun gives
`:passes_alone`, the runner lifts the pause and admits held lanes in the
same pass, with their directories already compiled. The warning of
`testing/FR-1006` names the tests as today. No recursive second pass runs,
so no `compile_lanes: :built` round starts.

**D3. Any fail: today's path.** When a rerun gives `{:fails_alone, _,
_}`, the runner sets the stop of `testing/FR-1073`, withdraws waiters
(`testing/FR-1328`), and after the last running lane ends runs the reruns
of `testing/FR-1302` as it does today. Their result decides the verdict.
The at-once rerun ran under the load of the running lanes; the after-drain
rerun runs with the pool empty, so a load-only failure in the at-once
rerun is not a final red. This keeps today's protection whole and only
adds an early way out.

**D4. Unnamed failures stop as today.** A lane that ends without named
failed tests (a timeout, a crash, an exit before ExUnit's report) or with
more than 10 sets the stop at once. `GATEHOUSE_KEEP_GOING=1` is unchanged:
no pause, every lane starts, reruns after the last lane.

**D5. Phases are timestamps the runner already passes.** The suites step
records four monotonic marks: selection done, shared build compiled, lane
directories compiled (the last directory's compile end), first lane
admitted. Its report prints them as one line, "before the first lane:
selection N s, build N s, directories N s, slot N s". Each waiting lane
carries a `waiting_for` term: `{:dir, dir}`, `{:writer, step, package}` or
`{:slot, reason}`, where `reason` is the pool's refusal (`:cores`,
`:memory`, `:cap`, `:turn`). The progress line groups waiting lanes by it,
"waiting: 2 for compile of packages/x, 1 for a slot (memory)".

**D6. Measure the pre-start wait, then fix it.** `74a37b01`'s 125 s is not
slot admission, but the logs cannot say which of the other phases it was.
Recommendation taken: ship D5 and decide the fix from 10 dev1 runs; the
fix is a follow-up change, named in task 3.2.

## Reuse record

- `Gatehouse.Tests.Lanes.retry_failures/5` and its statuses
  (`testing/FR-1006`, `testing/FR-1302`): D1 calls it earlier, it does not
  add a rerun path.
- The slot pool's pause and withdrawal (`testing/FR-1328`): D1 uses the
  pause without the withdrawal.
- The recursive second pass (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:757-776`): kept for D3; D2 bypasses
  it.
- `Gatehouse.Tests.StartOverhead`: considered for D5's phases. It measures
  a lane's own start, after admission, so it does not cover the time
  before the first lane; D5 adds marks before it and leaves it as is.
- The progress line (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:499`): D5 extends its "waiting" part, the
  rest stays.

## Enforcement

`testing/FR-1423/S1` to `S3` in
`packages/gatehouse/test/gatehouse/tests/lanes_resume_after_alone_test.exs`
and `testing/FR-1424/S1` to `S2` in
`packages/gatehouse/test/gatehouse/tests/lanes_start_phases_test.exs` run in
every gate that selects Gatehouse. Task 3.1 checks the Metric on dev1.

## Risks / Trade-offs

- [A test that fails under load passes the at-once rerun, and its lane's
  red was a real defect hidden by luck] → The same rerun after the drain
  passes it today as well; `testing/FR-1006` reports it `passes alone` in
  both paths. The verdict does not change, only its time.
- [The at-once rerun takes a slot from a running gate] → It takes one slot
  for 1 to 10 tests, and admission is paused while it runs, so no lane
  competes with it.
- [A second failure during the at-once rerun] → D1 queues its rerun; D3
  applies if any rerun fails.

## Migration Plan

None. Rolling back restores the stop at the first failure and the second
pass.
