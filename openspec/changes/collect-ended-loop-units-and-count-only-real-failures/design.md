## Context

`Watch.unit/4` starts `mix lagrange.loop COMMAND` with `systemd-run
--user --unit NAME --slice ... --collect` and an `ExecStopPost` reap.
Outcome codes are `converged: 0, waiting: 10, stalled: 12, refused: 16,
failed: 20`; an uncaught exception exits 1. Orchestrators start answers
and reruns by hand with their own `systemd-run` lines, without
`--collect`, so a non-zero exit leaves a failed unit until a person
resets it.

## Goals / Non-Goals

**Goals:** no failed unit lingers, and the failed-unit figure means a
crash. **Non-Goals:** those of the proposal.

## Decisions

**D1. Outcome codes are success to systemd.** `SuccessExitStatus=10 12
16` on every loop unit: the outcome is in the loop's store, not in the
unit state.

**D2. `--unit` replaces hand lines.** `run` and `answer` with `--unit`
call `Watch.unit/4` with a name `lagrange-loop-<loop8>` or
`lagrange-answer-<run8>`, so one code path sets the properties.

**D3. Collect what ended.** The watch's tick runs `systemctl --user
list-units --all --state=failed --plain 'lagrange-*'`; for a unit whose
`MainPID` is 0 it reads `ExecMainStatus`, records an event `unit_ended`
with unit, code, outcome name (or `crash`) and the run id parsed from
the name, then resets it. A unit with a live process is left alone.

**D4. Status reads events.** "failed units" counts `unit_ended` events
with code 1 or 20 and units still failed; the outcome codes no longer
count.

## Risks / Trade-offs

- [A reset hides a crash] -> the event is written before the reset, and
  status counts it.
- [A unit from another tool matches the prefix] -> only the three
  prefixes the loop owns.

## Reuse record

- `Watch.unit/4`: reused by `--unit`.
- The status daily row: its count source changes.
- `systemctl` already called by the watch.

## Forward review

### Related changes

- `free-the-slots-parked-loops-hold` (what happens to the parked run; unchanged).
- `fix-five-loop-gaps-found-on-1120` (the answer unit shape, `lagrange-answer-<run8>`).
- `end-and-repair-parked-runs` (repairs runs, not units).

### Options

Two-way door: unit properties and a collection pass.

### Load and time budget

One `systemctl` listing per tick.

### Complexity

Linear in failed units.

### Resource bounds

At most the listed units per tick.

### Recursion and re-entry

Idempotent: a reset unit is not listed again.

### Failure and degraded mode

No `systemctl`: the pass is skipped and the tick says so once.

### Security and tenancy

n/a: the loop account's own user units.

### Public interface

`--unit` on `run` and `answer`.

### Observability

`unit_ended` events; the status line's failed-unit count.

### Second and third step

The orchestrator brief points to `--unit` instead of `systemd-run` lines.
