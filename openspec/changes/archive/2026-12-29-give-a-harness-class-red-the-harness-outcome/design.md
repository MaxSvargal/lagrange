## Decisions

- D1: `outcome/2` asks the `coding-loop/FR-1925` class of the run after the exit 0 and exit 75 clauses and before `person_red`; a class `harness` gives `harness`. The environment kind clause stays, since it is the earlier signal for a run that has no log yet.
- D2: the deps fetch failure cause is read from the log line, "reference is not a tree" or "not our ref", and is named `deps_fetch` with class `harness`.

## Evidence

- On 2026-12-10, run 226 (loop 3d3853f6) on the 130 route: `mix deps.get` failed with "fatal: reference is not a tree: 39113bdf38", and the run was recorded as cause unknown, class `harness`, outcome `red_agent`.
- Precommits on 2026-12-08 and 2026-12-09 that ended on wall time (exit 124) were class `harness` and outcome `red_agent`.

## Forward review

### Related changes

- `cut-red-and-harness-gate-time` (`coding-loop/FR-1925`): its class and cause are read by the outcome; its class rules stay as they are.
- `coding-loop/FR-527`: modified, one more clause on the outcome.

### Options

Two-way door: one clause in `Runner.outcome/2` and one cause rule. Rejected: re-deriving the class inside the watch (a second reading of one run, the defect this change removes).

### Load and time budget

None: the class is read from the record the run already holds.

### Complexity

O(1) per gate run; one log pattern match for the cause.

### Resource bounds

None new: one log line is matched per run.

### Recursion and re-entry

n/a; the outcome is a pure function of the check, the exit and the class.

### Failure and degraded mode

A run with no class keeps the outcome it has today, so an unreadable log never turns a red into `harness`.

### Security and tenancy

None new: no data leaves the host and no actor check changes.

### Public interface

`Lagrange.Loop.Runner.outcome/2` keeps its signature; `status` and `metrics --gate-time` read the same outcome. Compatible: events with an outcome keep it.

### Observability

`status` prints the harness hours that were `red_agent` hours; the cause `deps_fetch` appears in the `coding-loop/FR-1925` report.

### Second and third step

A cause rule for each further harness fault seen in the gate time report, one at a time.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex:5901`.
