## Context

`Gatehouse.Gates.Overload` samples the one-minute load while a step runs and calls a sensitive step's red an overload
red when the highest load reached the ceiling, cores times 1.5. On 217 load is 29 to 40 against 24 all day, so every
sensitive red is overload and waits for a seat that is never under the ceiling. Load average counts runnable and
uninterruptible threads of the whole host; Linux pressure stall information says how much of the time tasks waited
for a CPU, and a cgroup's `cpu.pressure` says it for that cgroup alone.

## Decisions

- **D1. Steady is the default.** Few steps can fail from load: those that run tests, boot a product, or have a clock.
  Declaring the few is shorter than declaring the many, and a forgotten declaration now costs a red that is reported
  at once (rerun by hand or by the loop) instead of 10 minutes of every gate. `gates.check` catches the commonest
  forgotten case, a step that runs `mix test`.
- **D2. The steps that declare `:sensitive`.** On Lagrange: `affected` and the other suites steps, `doctests`,
  `dsl_examples`, `rule_tests`, `package_tests`, `loop.rehearsal`. Task 1.1 settles the list from the step table and
  the rerun outcomes in 217's logs (a step whose overload rerun ever passed stays sensitive). `starter` is declared
  steady today and stays so.
- **D3. The gate's own stall, then the host's, then load.** The cgroup file answers "was this gate starved"; the host
  file answers "was the host busy"; load is all macOS has. The share is the growth of `some total` (microseconds) over
  the step's span, so a short step is judged by its own seconds, not a 60-second average.
- **D4. One bound, the lane gate's.** `GATEHOUSE_CPU_PRESSURE` defaults to 20, the default of `LANE_GATE_CPU_PRESSURE`
  (`deployment/FR-1586`); the loop host role sets both from one value.

## Evidence

- `packages/gatehouse/lib/gatehouse/step.ex:106`, `packages/gatehouse/lib/gatehouse/gates/overload.ex:224`, `packages/gatehouse/lib/gatehouse/table.ex:325` (gates.check),
  `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:150`.
- 217's pressure and load (proposal, `## Evidence`).

## Forward review

### Related changes

- `rerun-only-load-sensitive-steps-on-overload` (approved): the default this turns.
- `rerun-an-overload-red-only-where-load-can-change-it` (approved): unchanged.
- `count-a-hosts-effective-cores-in-its-load-rules` (approved): the fallback's ceiling.
- `admit-a-gate-run-by-cpu-pressure-and-free-memory` (approved and built): the same file at admission.
- `derive-a-hosts-gate-settings-from-its-facts` (draft): may derive the bound later.

### Options

Two-way door: a default and a reader; both revert in one commit.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Steady default, pressure from cgroup then host then load | two functions, 16 lines deleted | same | a test step left undeclared | ~120 |
| Keep the default, declare every static step steady | 30 declarations | one per new step | each new step waits 10 min until declared | ~30 |
| Raise the ceiling on 217 | one setting | per host | hides real starvation | ~2 |
| Choice: steady default and pressure | | | | |

Switch if: steps that need a rerun keep landing undeclared despite `gates.check`; then make the finding blocking.

### Load and time budget

Two small file reads per step (start and end); one per seat judged.

### Complexity

O(steps).

### Resource bounds

None held.

### Recursion and re-entry

n/a: a rerun is judged once, as today (`testing/FR-1349`).

### Failure and degraded mode

An unreadable or malformed pressure file falls to the next source; the source is in the event.

### Security and tenancy

Reads the gate's own cgroup and the host's `/proc`; no tenant data.

### Public interface

`load:` default changes; `GATEHOUSE_CPU_PRESSURE`; `stall` and `stall_source` in `gate_step` events.

### Observability

The stall percent and source on each red step's row and event.

### Second and third step

Derive the bound per host (`derive-a-hosts-gate-settings-from-its-facts`); judge the suites step's per-test timeouts
by the same stall.

## Open questions

- 217's host pressure sits near 47 percent, over the bound of 20, so a seat on 217 rarely takes a rerun by `some
  avg10`. Options: (a) keep 20 and let the rerun go to another seat or wait, as today; (b) judge the seat by the gate's
  cgroup only and run the rerun at once on its own seat; (c) a bound of 60 on 217. Recommended: (a) until task 3.1
  measures the cgroup stall of gates on 217.
- `testing/FR-1378/S2` names `affected` "which declares no `load:`". Options: (a) a spec change request on
  `rerun-only-load-sensitive-steps-on-overload` to give its fixture `load: :sensitive`; (b) archive that change first
  and let this one's delta replace the default. Recommended: (a).
