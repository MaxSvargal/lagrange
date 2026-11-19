## Context

`Gatehouse.Gates.Overload` (`packages/gatehouse/lib/gatehouse/gates/overload.ex`)
samples the load while a gate runs, and `apply/4` reruns, one after another,
every result that failed at a highest load at or over the ceiling. Each
`rerun/3` computes its own deadline (`deadline/0`, 10 minutes or
`GATEHOUSE_OVERLOAD_WAIT_MS`) and `pick/2` polls every 15 s until a seat is
under its ceiling. `over?/2` exempts such a red from the cheap stop of
`testing/FR-1308`. Nothing asks what the step does: a formatter red and a
test timeout are treated alike.

A step already says much about itself in `Gatehouse.Step`: `suites`, `slot`,
`tier`, `check`, `inputs`. `slot` marks a step heavy enough to hold a seat,
not one that load can fail (`source_rules`, `gettext` and `openspec.check`
are slotted and read files only). `check` names a `Gatehouse.Check`, whose
contract is "a check over the project's files: `findings/1` returns what it
found under the root".

A load-caused red has few sources inside one step: a timeout (an ExUnit
`assert_receive`, a test or call deadline, a timed child process) or a race
that only shows when slow. `Gatehouse.Gates` already reruns in place a step
that exited on a timed-out call to `:application_controller` (`gates/FR-033`)
and `testing/FR-1006` reruns a failed test alone. A step that reads files and
decides has none of these sources.

## Goals / Non-Goals

**Goals:**
- A red that load cannot cause is reported at once and does not wait.
- One gate run waits for a seat at most once.
- Today's behaviour for every step nobody has judged.

**Non-Goals:**
- Fixing the seat ceiling of dev1's lane gate seats (Open question).
- Learning sensitivity from history (D1, option C).

## Decisions

### D1. How a step's load sensitivity is known

A step field `load:` takes `:sensitive` or `:steady`, and
`Gatehouse.Step.load/1` answers for any step:

1. the declared `load:`, when set;
2. `:steady` when the step runs a `Gatehouse.Check` (`check:` set): its
   findings are a function of the files under the root, by the behaviour's
   contract;
3. `:sensitive` otherwise.

A wrong value is refused where the gate builds its steps, as other step
fields are, naming the step.

`Overload` asks `Step.load/1` in its one overload test (`overload?/3`, used
by both `apply/4` and `over?/2`), so a steady red is not an overload red at
all: it is not rerun, it is a cheap red when its tier is cheap, and its
report line gains "failed at load L over ceiling C on SEAT; load-steady, not
rerun". The `gate_step` event keeps `load_max` and `ceiling` for it, so a
mislabelled step stays visible.

Alternatives weighed:

| Option | Cost now | Cost at 10x steps | Risk | Lines |
|---|---|---|---|---|
| A. Declared, then `check:` derives steady, else sensitive (chosen) | 9 declarations in Lagrange | one line per new static step, or none if it is a Check | a static step nobody declared keeps waiting, as today | ~40 |
| B. Steady unless `suites: true` | no declarations | none | `package_tests`, `loop.rehearsal`, `tree_guards` and any product step with a timeout go red under load with no rerun; RESHER's verdicts change on upgrade | ~25 |
| C. Learned: a step whose overload reruns ended red again N times is steady | a store and a threshold | grows with steps | needs reruns that find a seat, which dev1's lane gates never did; a real load flake on one tree poisons it | ~150 |

**Why the default for an undeclared step is sensitive.** Not rerunning can
only turn a load flake into a false red; rerunning can only cost a wait. A
false red sends an agent after a finding that is not there, and in a product
that took the old behaviour it changes a verdict with no change of its own.
With D2 the wait of a wrong `:sensitive` is at most one bound per gate run,
so the safe side is cheap. B's false reds land on steps that do run timed
work: `package_tests` (no `suites: true`, runs package suites),
`loop.rehearsal` and `tree_guards` (13 of the 45 measured overload reds on
the Mac were these and `affected`).

**What is declared.** Gatehouse declares `load: :steady` on its built-in
`format`, `source_rules` and `registries` (`Gatehouse.Steps`); Lagrange on
`proposal_checks`, `package_surface`, `boundary.packages`, `gettext`,
`packages compile alone` and `openspec.check` (`ops/lib/gates.ex`). These
are the 9 steps behind 43 of the 62 measured overload reds (proposal, Why).
Compile steps are steady: a build race already has its own rerun.

Switch if: a `gate_step` event shows a steady step red over the ceiling and
green on the next run of the same sha with no edit, twice in a week; then
that step is declared `:sensitive`, or option C is taken up.

### D2. The wait when no seat is under its ceiling

One deadline per gate run, not per rerun. `apply/4` holds it: it is unset
until the first rerun begins to pick a seat, then fixed at that time plus
the wait (10 minutes or `GATEHOUSE_OVERLOAD_WAIT_MS`), and every later
`rerun` of the same `apply/4` call picks against it. A rerun that found a
seat runs to its end; the deadline bounds only the wait. When the deadline
passes with no seat under its ceiling, the red in hand and every overload red
after it in that call are failed at once, each with the readings line, and
the gate prints "waited N minutes for a seat under its ceiling" once.

A seat whose reading fails (ssh exit 255, "Host key verification failed", a
timeout) counts as over its ceiling for that look and is named in the
readings line with its error, as `Seat` readings already name a seat that
does not answer. It does not shorten or lengthen the deadline.

Alternatives weighed: no wait at all (fail at once when no seat is under its
ceiling) loses the S1 case of `testing/FR-1349` whenever the gate's own steps
are what loaded the seat, since the load falls once they end; a wait that
scales with the number of reds is what made two dev1 runs wait 40 minutes.

Switch if: the measured share of reruns that found a seat after more than 5
minutes of waiting is under 1 in 10; then the bound drops to 5 minutes.

## Risks / Trade-offs

- [A step declared steady is in fact load-sensitive] -> it goes red under
  load with no rerun, a false red the agent reruns by hand; the report line
  says it was load-steady and names the load, and D1's switch condition
  catches a repeat. The one measured green overload rerun was `source_rules`
  (red in 100 s on the Mac at load 27.29 over 21, green in 7247 s on dev1),
  a step this change declares steady. The event holds no output, so whether
  load or a different tree made the difference is not known; the rerun ran
  the committed tree on dev1, the first run the working tree on the Mac.
- [A product relies on its static steps being rerun] -> undeclared steps
  keep the rerun; only Checks and the declared built-ins change.
- [One shared deadline lets the first red's wait starve the others] -> the
  others would have waited for the same seats; a seat that comes under its
  ceiling serves them all in order.

## Forward review

### Related changes

`mix gatehouse.openspec.related "overload rerun load sensitive step"` named:
`route-heavy-runs-to-the-seat-that-finishes-first` (approved), which this
change depends on and narrows (`testing/FR-1349`);
`testing/FR-1006` (a failed test rerun alone), which stays the test-level
rerun; `record-test-durations-with-the-host-load` (draft), which records load
beside durations and does not touch gate reds; `coding-loop/FR-412` and
`testing/FR-072`, which do not apply.

### Options

Two-way door: a step field with a default and one deadline in one module;
removing `load:` restores today's behaviour, and no data is stored.

### Load and time budget

Saves the wait: MEASURED 2026-11-19, 140 minutes of dev1 lane gate waits on
2026-11-18 become 30, and up to 110 minutes of Mac rerun phases on
2026-11-17 and 18 become none (proposal, Why). `Step.load/1` is a field read
per failed step.

### Complexity

O(failed steps) per gate run, as today; the deadline is one integer.

### Resource bounds

No process, file or connection added. The wait holds the gate's process and
its seat readings for at most one bound per gate run, down from one per red.

### Recursion and re-entry

The rerun runs `mix gatehouse.step NAME --all`, a single step, which never
starts an overload rerun of its own (`testing/FR-1349`: a step reruns at most
once per gate run); unchanged here.

### Failure and degraded mode

A seat that does not answer is named and counted over; with every seat over,
the gate fails the waiting reds after one bound with every reading. A steady
red reads like any red, plus its load line.

### Security and tenancy

n/a: no secret, tenant or trust boundary is touched.

### Public interface

`Gatehouse.Step` gains `load:` (`:sensitive | :steady | nil`, default `nil`)
and `Gatehouse.Step.load/1`. A product that sets nothing keeps today's
behaviour except for steps that run a `Gatehouse.Check`. The report line of a
steady overload red and the single wait line are new text; the
`step_overload` and `gate_step` events keep their shape.

### Observability

`gate_step` events with `load_max >= ceiling` and `status` failed, grouped by
`Step.load/1`: the steady count is the waits saved, the sensitive count with
a `step_overload` event is the reruns that paid. The alarm is D1's switch
condition.

### Second and third step

Option C of D1 on top of the events this keeps; the seat ceiling of dev1's
lane gates; passing the gate's `MIX_ENV` to a local rerun so it skips the
second VM boot of `Gatehouse.Gates.in_gate_env/4`.

### Grounding

- `Gatehouse.Gates.Overload.apply/4`, `over?/2`, `rerun/3`, `pick/2`,
  `deadline/0` at the lane's head.
- `Gatehouse.Check` moduledoc; `Gatehouse.Steps.step/1` for `format`,
  `registries`, `source_rules` and the `{name, check}` builder.
- `ops/lib/gates.ex` `@slotted` and the `affected` step (`suites: true`, the
  only ops step with it).
- The measurements of the proposal, recorded in `docs/agents/measurements.md`.

## Reuse record

- `Gatehouse.Gates.Overload` (`testing/FR-1349`): its overload test and
  deadline are changed, its sampler, seat pick and rerun reused as they are.
- `Gatehouse.Step` fields `check` (the derivation) and `tier` (the cheap
  stop of `testing/FR-1308`, which needs no change once a steady red is not
  an overload red).
- `Gatehouse.HeavyRun.Seat` readings, which already name a seat that does
  not answer.
- `suites` and `slot` were considered as the signal and not used: `suites`
  misses `package_tests`, and `slot` marks weight, not timing.

## Open question for the owner

- **dev1 lane gate seats read a ceiling of 3.** Every overload rerun from a
  dev1 lane gate on 2026-11-18 met load 10 to 54 against ceiling 3, likely
  the cgroup bound of 2 CPUs times 1.5, and the dev1 remote seat answered
  "Host key verification failed". Options: (a, recommended) the lane gate
  seat reads the host's CPUs for the ceiling and the cgroup bound only for
  its own slots, a `testing/FR-1346` fix in its own change; (b) a lane gate
  never reruns on overload; (c) leave it, and D2 bounds the cost at 10
  minutes per run.
