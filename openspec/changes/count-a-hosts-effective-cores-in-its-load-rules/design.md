## Context

The check host is a virtual host whose hypervisor takes about half of the
CPU time its vCPUs want once they are busy (the proposal's Evidence). The
lane gate's load rules and the heavy seat's ceiling both count every vCPU,
so the host admits about three times the work it can run. On 2026-11-22
the inventory worked around this with a row env and a raised floor.

## Goals / Non-Goals

Goals:
- The lane gate measures the stolen share each time an entry claims a seat.
- A host can set its effective cores outright.
- The role carries the load per CPU, so no row env does.

Non-goals: the proposal's Non-Goals.

## Decisions

### D1 The stolen share is of the wanted time, not of all time

Steal shows only while a vCPU wants to run, so its share of all time is
small on an idle host and large under load. The share of the wanted time
reads the same thing under any load: the part of the CPU the host asked
for and did not get. Here the wanted time is user, nice, system, irq,
softirq and steal. Under 5% wanted time the sample is too thin to read,
and an idle host admits anyway, so the share is 0.

On 2026-11-22 the check host read 40% steal of all time and 54% of the
wanted time, which gives 14 effective cores of 32.

### D2 One second of `/proc/stat`, taken once per entry

The entry reads the `cpu` line, waits one second and reads it again,
before the claim lock. A second per entry is small next to runs of
minutes. A state file shared between entries would need its own lock and
an age rule. `LAGRANGE_LANE_GATE_STAT` names two files for tests, read in
order with no wait, as `LAGRANGE_LANE_GATE_LOADAVG` names the load file.

### D3 The set cores win, and the role passes them to the heavy seat too

`LANE_GATE_LOAD_CORES` over 0 skips the sample. The role renders
`lagrange_loop_effective_cores` over 0 as `GATEHOUSE_SEAT_CPUS` too, so
the heavy seat's ceiling (`testing/FR-1348`) and its scheduler share
(`testing/FR-1478`) read the same cores. The heavy seat itself does not
sample steal: it reads its CPUs once at start, often on an idle host.

### D4 The variables are checked in the play

An `assert` task before the env templates fails on a non-number, on a load
per CPU of 0 or less, and on negative cores. This follows the checks of
`lagrange_loop_lane_gate_budget`. Each failure message names its variable.

## Risks / Trade-offs

- A one-second sample is noisy under bursty load. Rounding down and the
  5% rule keep a thin sample from cutting the cores, and a host that wants
  a stable figure sets `lagrange_loop_effective_cores`.
- `coding-loop/FR-523` reads the loop's load as the load times one minus
  steal, against all the cores. That shrinks the load, where this change
  shrinks the cores. The two disagree on a stolen host, as the open
  question below says.

## Open Questions

- `coding-loop/FR-523` and this change correct for steal in opposite
  directions. On a host with 54% steal and a load of 30, `coding-loop/FR-523`
  admits turns on 32 cores at a load of about 14. This change counts 14
  cores at a load of 30.
  - Option a: leave `coding-loop/FR-523` as it is. It runs on the dev
    host, where steal is 1.7%.
  - Option b: an SCR to `coding-loop/FR-523` that reads the effective
    cores of D1.
  - Recommendation: b, after this lands and the check host's metric is
    read.
