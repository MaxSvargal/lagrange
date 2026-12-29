## Context

See proposal.md, "Why", for the motivation. This section holds the evidence and the code paths it points at.

## Evidence

MEASURED 2026-11-16, from the `lagrange-prepush` logs of `dev1` (`~/loops/logs/prepush-<sha8>.log`, 16 cpus):

| run | outcome | `affected` | CPU over wall | idle cores beside waiting lanes | `sobelow` | `packages compile alone` |
|---|---|---|---|---|---|---|
| `e0c8f1dd` | red | 4585.9 s | 3.9 | 1699 s | 312.8 s | 219.6 s |
| `59d9c2a6` | red | 2698.9 s | 3.8 | 953 s | - | - |
| `59633cbc` | red | 1885.0 s | 5.2 | 1152 s | 728.0 s | 253.6 s |
| `a1e90870` | red | 1180.2 s | 5.5 | 879 s | - | - |
| `0d8e3e32` | green | 277.8 s | 4.2 | 242 s | 191.8 s | 205.9 s |
| `bb645fdc` | green | 77.4 s | - | - | - | - |

Other runs of the same week: `sobelow` 794.6 s (`5d80e995`), `packages compile alone` 428.3 s (`599b16b9`). A dash is a value not read for this table.

- In every red run the first failing lane ended at 250-553 s. The step then ran every other item, and reran each failed test alone, one at a time, after all lanes had ended. That rerun phase alone took 132-2505 s.
- `e0c8f1dd` printed `183 items, 1577538 s predicted, about 397999 s of wall time on 16 lanes`. 113 items were one file of `lagrange_model_access` and 21 were `ops` rank 3. `ops-r3-1of21` was predicted at 397999 s and ran 410 s. About 20 items named no test file, and each ran the whole `lagrange_model_access` suite in 103-173 s.
- At 244 s of `0d8e3e32`, one lane ran, one waited, the 1-minute load was about 3 and the sampler read 7 idle cores. No lane was admitted.
- MEASURED 2026-11-16 (orchestrator's report, prepush of `939c62e1` on `dev1`, 71 min): `affected` ran 3307 s at 2.8 cores of 16 over its wall and 1.6 lanes on average, with 1855 s of idle cores beside waiting lanes. The plan predicted 77035 s over 97 items. Its longest item, 41404 s, was `lagrange_engine` as one item of about 190 test files under `--max-cases 4`, so that one item was the step's critical path. The cut's share is the predicted total over the lane cap, about 4815 s on 16 lanes, and a pooled bin above the share holds one file. An item of 190 files at 41404 s therefore came from a lane cap near 1 or from the directory run as one machine-global item, not from the pooled cut. D3 takes out files above the share and merges small bins, but it does not split a directory the plan runs as one item. D2's per-file cap bounds a runaway file's prediction. D4's window and measured settling cores address the idle cores beside waiting lanes. Task 7.1 reads from that log's plan line which of the two it was.

### Code paths

- The stop rule (`testing/FR-1073`): `Gatehouse.Tests.Lanes` sets a stop flag on the first failing lane unless `keep_going`. A lane that gets its slot afterwards returns `:not_started`, and the step prints `not started after the first failure`. On `dev1`, `deployment/FR-257` sets `GATEHOUSE_KEEP_GOING=1` (`loop_host` `defaults/main.yml` `lagrange_loop_keep_going: 1`, `files/lagrange-prepush` `--setenv=GATEHOUSE_KEEP_GOING="${PREPUSH_KEEP_GOING:-1}"`), so the flag is never set.
- The reruns alone (`testing/FR-1006`) run after every lane has ended, in one sequential map over the lanes' statuses, whatever the first lane found.
- The cut (`testing/FR-1243`): `cut/3` tries item counts upward from `ceil(predicted / share)` and takes the first cut whose every bin fits the share. When one file alone is above the share, no count fits, and the fallback is `Affected.balanced(files, weighted, length(files))`, one file per item. `balanced/3` is a longest-first packing that puts zero-time files into the lowest empty bin, so a cut with more bins than files that have time leaves bins with no file. `items/2` turns an empty bin into `mix test` with no file argument, which runs the whole directory.
- The prediction (`testing/FR-1244`, train `train-1117` tree, not yet on `main`): `Prediction.ratio/1` is the median of `actual / base` over the directory's last five lanes. `Prediction.fill/4` predicts a file with no row as its test count times the directory's median per-test time. `Recorder` stores a test's time as `div(microseconds, 1000)`, so a sub-millisecond test records 0 ms.
- Admission (`testing/FR-1242`): `room/2` admits when `cores - settling - 1 >= headroom + 1`, where `cores` is one 1-second `/proc/stat` sample of the whole machine and `settling` counts every lane admitted in the last 30 s as one core. Memory is checked against `Budget.cost("lane")`, a fallback until a baseline exists.
- The static steps: `ops/lib/gates.ex` declares `sobelow` (`Gatehouse.Steps.step(:sobelow)`) and `packages compile alone` (`Runs.packages_compile_alone/0`) with no `paths:` or `scope:`. So `Gatehouse.Gates.passed_earlier/…` skips them only on an identical tree, and a proof is never on the tree of an earlier pass. This is the evidence for `testing/FR-1306`, which moved to `spend-the-prepush-on-what-changed` (D11) on 2026-11-16.
- The heavy turns (`testing/FR-935`, `testing/FR-1094`): `Gatehouse.HeavyRun.turn/2` hands a waiting container scenario its turn whatever another step found, and the stop flag of `testing/FR-1073` lives inside one step, so a red unit lane does not stop the heavy work waiting beside it. `testing/FR-1123` closes this (D5).

## Goals / Non-Goals

**Goals:**

- A red proof ends within the running items' time after its first red lane, plus at most one rerun alone.
- No step predicts a lane above any recorded or derived bound, and no item runs a suite it was not given.
- Admission uses the cores that are idle over a window, not in one sample.
- A gate's first failure stops its waiting heavy work and reaches the run record within seconds.

**Non-Goals:**

- No change to how tests are selected (`select-tests-by-the-functions-they-reach`) or how load flakes are classified (`name-the-load-flakes-and-fix-them-at-their-causes`).
- No new store: the bounds read the duration rows `Gatehouse.Tests.Store` already keeps, plus one peak-memory row per directory.
- No change to the heavy-run seats or the start admission of a whole prepush (`deployment/FR-395`).

## Decisions

### D1. The server proof stops at its first red, and keeps going on request

Superseded in its default by `keep-a-prepush-going-and-stream-each-red` (owner, 2026-12-04; SCR-002): `lagrange_loop_keep_going` defaults to 1, and only settings of 0 stop the proof at its first red. The text below is the decision as first taken; its `--keep-going` and `--nightly` rules stand.

`lagrange_loop_keep_going` defaults to 0. `lagrange-prepush --keep-going` (carried through the heavy-run queue's `--admitted` start) and `--nightly` set `GATEHOUSE_KEEP_GOING=1` for that run. `testing/FR-1302` then ends the reruns alone at the first test that fails alone. Reruns go in the order the lanes failed, so the first red is the one confirmed.

`keep-the-server-proof-going-after-a-failure` (archived 2026-11-12) set keep-going on purpose: at that time a round took about an hour and showed one failure. This change makes a red round short. A round ends near the first red lane (250-553 s in the runs above) plus the items running at that moment, and the bounded plan of D2 and D3 keeps those items short. Four short rounds then cost less than one long round, and the person reads the confirmed failure first. A person who wants the full list asks for it with `--keep-going`. The nightly run keeps going, because it is a report and not the gate on a push. `gates/FR-019` keeps a loop run going, and S3 of that requirement allows `GATEHOUSE_KEEP_GOING=0` to restore the stop rule on a reference run, so this decision does not conflict with it.

Alternatives considered:

- *Keep keep-going and only rerun in parallel.* This removes the 132-2505 s rerun phase, but not the 900-4000 s of items after the first red.
- *Stop new items and still rerun every failure.* A red step is red once one test fails alone. Classifying the others is the job of `name-the-load-flakes-and-fix-them-at-their-causes`, and `--keep-going` still does it.

### D2. The 397999 s prediction, and the bound on it

Root cause. `Prediction.ratio/1` divides a lane's actual time by its predicted base. The actual includes the fixed start of a `mix test` item, about 1.7 s for `ops`. Single-file items of `ops` rank 3 had bases of 5-40 ms, so their ratios were in the hundreds and thousands. One recorded row is base 36 ms, scaled prediction 39006 ms, actual 1677 ms: a ratio of 1083. The median of the directory's last five lanes reached about 1000. That multiplied `test_kit_build_test.exs`, recorded at 370-407 s, to 397999 s. The effect feeds itself. A huge prediction makes the share huge and the cut falls back to single files (D3). Single files give more tiny-base lanes, and those raise the ratio further.

Fix (`testing/FR-1303`):

- Only lanes predicted at or above the item floor seconds (20 s) count toward the ratio. There a 1.7 s start is under 10%.
- A file's scaled prediction is capped at its largest recorded time times the factor (2). A file with no row is capped at its directory's slowest recorded file times the factor.
- A test under 1 ms counts as 1 ms in the per-test median, so `fill/4` never predicts zero.

Alternatives considered:

- *Drop the ratio.* `testing/FR-1244` is approved, and a directory that runs uniformly slow under load is still predicted better with it.
- *Fit start cost plus ratio per directory.* This needs two parameters from five noisy samples, and the floor already makes the start cost small.
- *Clamp the ratio to the factor.* This contradicts `testing/FR-1244` S3, which expects a ratio of 3 with a factor of 2.

### D3. The cut takes long files out first, drops empty bins and merges tiny ones

`testing/FR-1304`: files predicted above the share become items of their own. The rest of the directory and rank are cut to the share as today. An empty bin is dropped, so an item never runs the whole suite. Bins below the floor (fewer than 4 files and under 20 predicted seconds) merge into their neighbour longest-first. Both floor values are settings (`tests: [item_floor: [files:, seconds:]]`). The file floor protects a cut whose predictions are all small and uncertain, as with files that have no row.

Alternative considered: *a seconds floor only.* Files without a row are predicted from their test counts, which can be far off. Four files per item keeps the start cost spread over real work either way.

### D4. Admission reads a window, counts what settling lanes use, and learns memory

`testing/FR-1305`:

- `Budget.idle_reader/1` already samples `/proc/stat` every second. Admission uses the mean of the last `admission_window` (5) samples.
- A lane in the 30 s settle window counts its own processes' CPU time since start over its age, read from `/proc/<pid>/stat` of its OS process and children, instead of one core.
- A lane's peak resident memory (`VmHWM` of its OS process) is recorded per directory beside its durations. The median of the last five is the lane's cost from then on. Before the first record, the fallback cost stays.

Alternatives considered:

- *Use the load average.* The 1-minute load lags by tens of seconds and counts processes blocked on I/O, so it would admit on a host that just became busy.
- *Lower the headroom.* That admits more on a busy host as well, which is where `name-the-load-flakes-and-fix-them-at-their-causes` finds its flakes.
- *Shorten the settle window.* A lane's start spike (compile check, sandbox checkout) is real. Measuring it is better than ignoring it sooner.

### D5. Stop waiting heavy work at the first failure and say so at once (`testing/FR-1123`)

Moved from `slim-the-docker-tier` Decision 11 with task 10.1 (now 2.3) on 2026-11-16. Decided by the owner, 2026-11-16: the stop at the first red is this change's subject, and leaving it in `slim-the-docker-tier` kept it behind that change's harness groups. The step-level end of a fully skipped static step (`testing/FR-1306`, the former D5 and task 6.1) moved the other way, to `spend-the-prepush-on-what-changed` D11, beside the per-project skips it builds on.

`testing/FR-1073` stops new lanes inside one step. The gate runner holds one run-wide "failed" flag, set by any blocking lane or step. While it is set, `Gatehouse.HeavyRun.turn/2` returns `:cancelled` to a waiter instead of a turn, and the tier lane marks that scenario not run. The failure line is written to stdout and appended to the run's record (the ledger row the server loop reads) as the lane ends, with step, lane, file and first failing test, so `lagrange-prepush` and the loop see red within seconds. D1 makes the stop the default on `dev1`; this decision carries it across steps and into the heavy-run turns.

- Saving: on a red run, the verdict arrives when the first failing lane ends instead of after the turn queue drains: about 1000 to 2000 s per red run on the measured mix, and about 45 % of server runs are red. Elbaum et al. (FSE'14) report most of the gain of prioritisation comes from reaching the first failure sooner.
- Could miss: nothing in the verdict, which is red either way. A second, independent fault in a cancelled scenario is found one round later.
- Closed by: cancelled scenarios are named and record no pass, so the next run selects them; `GATEHOUSE_KEEP_GOING=1` runs everything when a full list of failures is worth the wait.
- After a red of the prepush cheap stage the flag does not apply: `testing/FR-1308` of `stop-a-prepush-at-its-first-cheap-red` owns the stop of unit lanes and running steps, and a keep-going run still starts none (SCR-001).

### D6. Where this change meets approved requirements that are not archived

`testing/FR-1242`, `testing/FR-1243` and `testing/FR-1244` belong to `spend-a-gates-wall-time-on-its-idle-cores`, and `testing/FR-1073` belongs to `speed-up-the-dev-loop`. Both changes are approved and not archived, so a MODIFIED delta here cannot name these requirements. The ADDED requirements here name the clause each one narrows:

- `testing/FR-1303` narrows the ratio of `testing/FR-1244`.
- `testing/FR-1304` makes the "unless one file alone is longer" clause of `testing/FR-1243` precise.
- `testing/FR-1305` replaces the whole-core settle count of `testing/FR-1242`.

Approving this change approves those narrowings. Archive order is `spend-a-gates-wall-time-on-its-idle-cores` first, then this change. `testing/FR-1303` also needs the `Prediction` module of `testing/FR-1244`, which was in the `train-1117` tree and not on `main` at `bb645fdc`, so task 3.1 started after it landed. `Gatehouse.Tests.Prediction` is on `main` now (read 2026-11-16), so that precondition is met.

### Enforcement

Each requirement is graded by the scenario tests that `contract.yaml` names. These are fixture tests over fake lanes, fake samplers and a temporary store, so no timing depends on the host. Task 7.1 checks the outcome on `dev1` and records it in `docs/agents/measurements.md` as a before and after with `MEASURED <date>`. The step's existing warning for a run above its wall bound (`testing/FR-1243` S4) and its idle-core seconds (`testing/FR-1242`) keep reporting on every run after that.

### Reuse record

| candidate | what it does | decision |
|---|---|---|
| `Gatehouse.Tests.Lanes` stop flag and `not_started/1` (`testing/FR-1073`) | stops new lanes, names them | adopted; D1 only sets the default and adds the rerun limit, and D5 sets one flag for the whole run |
| `Gatehouse.Tests.Lanes` `retry_failures` (`testing/FR-1006`) | reruns failures alone | adopted; ordered by failure and limited under the stop rule |
| `gates/FR-020` failure report (`report-every-failure-in-one-run`) | `not_run` list | adopted where written; not built yet, so the step's output carries the names too |
| `Gatehouse.Tests.Prediction` (`testing/FR-1244`, train tree) | ratio and fill | adopted and bounded, not replaced |
| `Gatehouse.Tests.Affected.balanced/3` | longest-first packing | adopted; the cut drops its empty bins and merges tiny ones |
| `Gatehouse.Tests.Store.durations/2` and `record_duration/4` | last five samples, median | adopted for the per-file maximum and for a peak-memory row |
| `Gatehouse.Tests.Recorder` | per-test times | adopted; the 1 ms floor is applied where the median is taken, so stored rows stay as they are |
| `Gatehouse.Budget.idle_reader/1` and `available/1` | 1 s idle sampler, free memory | adopted; the window is a mean over samples it already takes |
| `Gatehouse.HeavyRun.machine_slots/0` | the machine cap | unchanged |
| `Gatehouse.HeavyRun.turn/2` (`testing/FR-935`, `testing/FR-1094`) | hands a container scenario its turn | adopted; D5 adds the `:cancelled` answer under the run-wide flag || `lagrange-prepush` option parsing and the heavy-run queue's `--admitted` start | run options | adopted; `--keep-going` travels like `--nightly` |

## Risks / Trade-offs

- [A red proof shows one failure, and a second latent failure needs another round] → Rounds are short (D1). `--keep-going` gives the full list on request, and the nightly run keeps going.
- [The per-file cap under-predicts a file that really got slower] → The cap is twice its slowest recorded time, and the next run records the new time. Under-prediction costs balance, not correctness.
- [More admitted lanes surface load flakes] → The headroom and the memory reserve stay. Reruns alone still classify a failure as a bug or as load. Flakes found this way go to `name-the-load-flakes-and-fix-them-at-their-causes`.
- [The per-lane CPU reading misses work outside the lane's process tree, such as a database] → The windowed machine-wide idle reading still bounds admission. The settle count only stops one whole core being charged for a lane that has not used it.
- [`VmHWM` is Linux-only] → On another system no peak is recorded and the fallback cost stays, as today.

## Migration Plan

1. Land the gatehouse tasks (2-4). They take effect on the next proof without a converge.
2. Converge the `loop_host` role on `dev1` for task 2.2. `PREPUSH_KEEP_GOING=1` lands in `prepush.env` (SCR-002).
3. Measure (task 7.1).

To stop a proof at its first red, set `lagrange_loop_keep_going: 0` in the host's variables and converge. `tests: [item_floor: [files: 1, seconds: 0]]` turns the floor off. `admission_window: 1` returns to one sample.

## Open Questions

- The floor defaults (4 files, 20 s) and the 5 s window are first estimates. Task 7.1 reports the item counts and the idle-core seconds, and the defaults can be retuned from them without changing the specs.
