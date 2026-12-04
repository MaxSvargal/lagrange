## Why

The overload rerun of `testing/FR-1349`
(`apply/4` at `packages/gatehouse/lib/gatehouse/gates/overload.ex:89` and
`rerun/3`) reruns every step that failed while its seat's load was over the
ceiling, and each rerun waits up to 10 minutes for a seat under its ceiling
(`deadline/0` at `packages/gatehouse/lib/gatehouse/gates/overload.ex:533`,
computed per rerun). Most of the steps it reruns cannot fail from
load: they read files and decide, and load only slows them. Their red is
the same red on any seat, so the wait is lost time and the rerun, when it
finds a seat, is a second run of a known finding.

- MEASURED 2026-11-19 on loop host dev1 (read only, the lane gate logs of
  `/home/dev1/loops/_loop/gates` from 2026-11-18): 6 gate runs reran 14
  overload reds, and every rerun ended "no seat came under its ceiling
  within 10 minutes", at a lane gate seat ceiling of 3. 11 of the 14 were
  steps that run no tests (`boundary.packages` 4, `gettext` 4, `packages
  compile alone` 1, `openspec.check` 1, `source_rules` 1); 3 ran tests or
  timed processes (`affected` 2, `tree_guards` 1). The waits ran one after
  another: 140 minutes in all, 110 of them on the 11 steps that run no
  tests; two gate runs (a prepush of `12f0055c` and a precommit of
  `4caca88d`) waited 40 minutes each.
- MEASURED 2026-11-19 on loop host dev1 (read only, the prepush logs of
  `/home/dev1/loops/logs` from 2026-11-18): 3 overload reruns, all of steps
  that run tests or the loop (`loop.rehearsal` 1, `affected` 2), all found a
  seat.
- MEASURED 2026-11-19 on the owner's Mac (the `gate_step` events of the
  Lagrange clone's `.git/gatehouse/events.jsonl`, 2026-11-17 and 18): 39 gate
  runs held 45 overload reds. 32 were steps that run no tests
  (`source_rules` 9, `proposal_checks` 8, `package_surface` 5, `registries` 5,
  `format` 4, `openspec.check` 1) and 13 ran tests or timed processes
  (`affected` 6, `loop.rehearsal` 6, `tree_guards` 1). 26 runs held only
  the first kind; their rerun phase is at most 110 minutes in all (each
  run's seconds less its longest step). One overload rerun went green, of
  `source_rules`, after 7247 s on dev1 against 100 s red on the Mac.

The figures are recorded in `docs/agents/measurements.md`. A red that
cannot come from load should be reported at once, as a calm red
is.

## What Changes

- **A step is load-sensitive or load-steady** (`testing/FR-1378`). A step
  may declare `load: :sensitive` or `load: :steady`. A step that declares
  nothing is steady when it runs a `Gatehouse.Check` (`check:`), whose
  findings are a function of the files, and sensitive otherwise, which is
  today's behaviour. A steady step that failed over the ceiling is failed at
  once, as a calm red: no rerun, no wait, and the cheap stop of
  `testing/FR-1308` applies to it. Its report line names its load, the
  ceiling and that it was not rerun. A sensitive step keeps
  `testing/FR-1349`.
- **Gatehouse and Lagrange declare their steady steps.** The built-ins
  `format`, `source_rules` and `registries` in `Gatehouse.Steps` declare
  `load: :steady`, and so do `proposal_checks`, `package_surface`,
  `boundary.packages`, `gettext`, `packages compile alone` and
  `openspec.check` in `ops/lib/gates.ex`: the steps the measurement above
  names. `affected`, `loop.rehearsal`, `tree_guards` and every step a
  product adds without a declaration keep the rerun.
- **The overload reruns of one gate run share one wait** (`testing/FR-1379`).
  The wait for a seat under its ceiling begins at the first rerun and ends
  10 minutes (or `GATEHOUSE_OVERLOAD_WAIT_MS`) later, for every rerun of
  that gate run, not 10 minutes for each. A seat that does not answer counts
  as over its ceiling and is named. When the wait ends with no seat under
  its ceiling, every overload red not yet rerun is failed at once with the
  seats' loads and ceilings.

## Non-Goals

- The dev1 lane gate seat ceiling of 3. It reads as a cgroup bound of 2 CPUs
  times 1.5 and makes every rerun from a lane gate wait the full 10 minutes;
  it is a `testing/FR-1346` question, named in design.md.
- Load sensitivity measured from history, and a steady default for every
  step that runs no suites. Design D1 weighs both and leaves them out.
- A test-level rerun. `testing/FR-1006` already reruns a failed test alone.

## Capabilities

### New Capabilities

### Modified Capabilities
- `testing`: adds `testing/FR-1378` (a load-steady step's overload red is
  reported at once) and `testing/FR-1379` (one gate run's overload reruns
  share one wait). `testing/FR-1349` lives in the approved change
  `route-heavy-runs-to-the-seat-that-finishes-first`, not yet in
  `openspec/specs`, so both are ADDED and this change depends on it.

## Metric

Minutes a gate run waits on overload reruns, from the `step_overload` and
`gate_step` events and the gate logs: on the measured days, 140 minutes on
dev1's lane gates become 30 (the 3 sensitive reds, one per run), and the 26
Mac runs that held only steady reds wait none of their 110 minutes.

## Impact

- `packages/gatehouse`, app `gatehouse`: `Gatehouse.Step` gains `load:` and
  `Gatehouse.Step.load/1`; `Gatehouse.Gates.Overload` reads it in its
  overload test and holds one deadline per gate run; the report line of a
  steady overload red; the `load:` line of the `Gatehouse.Step` moduledoc.
- `Gatehouse.Steps`: three `load: :steady` declarations; `ops/lib/gates.ex`: six.
- No Ash resource, no stored data, no host change.
