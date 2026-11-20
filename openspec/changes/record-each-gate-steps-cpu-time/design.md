## Context

See proposal.md, Why. A gate step runs in its own BEAM process under
`Gatehouse.Capped.run/3` (`Gatehouse.Gates.counted/3`), side by side
with other steps of the same gate. Some steps start OS processes (test
lanes through `Gatehouse.Tests.Watch`, `credo`, `dialyzer` through
ports); others run in the VM only. `Watch` already samples each lane's
process tree every second and keeps each process's CPU milliseconds at
its last sample (`testing/FR-1242`).

## Goals / Non-Goals

**Goals:** one `cpu_s` per step, close enough to compare steps and to
show a step's share of the gate's CPU.

**Non-Goals:** exact accounting of the BEAM's CPU per process, which
the VM does not offer.

## Decisions

### D1. OS processes: the trees under the step's ports, sampled

As built (supersedes the first draft, which had `Watch` send its tree sum
to the step and read other ports once at their exit): most steps start
their commands through `System.cmd/3`, not `Watch`, and a process can no
longer be read once its port has closed, so neither half of that draft
could measure them.

`Gatehouse.StepCpu`, one process per VM, traces port opens
(`:erlang.trace(:new_ports, true, [:ports])`) and keeps each OS port a
running step's processes opened, the step known by the opener's group
leader. Every 500 ms while such a port is live, one reader process takes
one table of every OS process (`/proc/<pid>/stat` on Linux, where `ps`
prints whole seconds; `ps -A -o pid=,ppid=,time=` elsewhere) and keeps
each process under each port at its last CPU reading. A step's start
and stop never wait on that reading; a stop waits only for a reading
already running or, while one of its ports is still open, one more. A
process that ends between readings loses at most its last 500 ms, the
bound `testing/FR-1242` accepts. A test lane's container work, which no
host process tree holds, adds the step's `container_cpu_seconds`.

Alternative: `/usr/bin/time` around each command. Rejected: it reports
the largest process, not the tree, as `size-local-gate-slots-by-measured-peak`
measured, and its flags differ on macOS and Linux. Alternative: the
cumulative children time of `erl_child_setup`. Rejected: macOS `ps -S`
does not report it.

### D2. The BEAM's share by reductions

At each reading and at a step's stop, `Gatehouse.StepCpu` takes the
VM's CPU (`:erlang.statistics(:runtime)`, every thread of the VM) and
the reductions of each running step's processes (those sharing its
group leader). The VM's CPU since the previous reading is shared among
the running steps by their reduction deltas; a step with no reductions
in that window gets none. On a gate that runs one step at a time a
busy step's share is the whole delta.

Alternative: scheduler wall time per scheduler. Rejected: it gives busy
time per scheduler, not per step.

### D3. Missing means unmeasured

A step that ended by its heap cap, a step that opened OS ports none of
which was ever read, a failed reading, or a VM where the port trace
could not be set writes no `cpu_s`. Readers show `not collected`
(`monitoring-console/FR-004`), so a 0 is never a guess.

### D4. Enforcement

`testing/FR-1388/S1` and `S2` run a fixture gate with a busy-children
step and a sleeping step in `packages/gatehouse/test/gatehouse/step_cpu_test.exs`
and read the `gate_step` events back; the same file runs a step busy in
the VM (the BEAM share) and a step whose only command ends before any
reading (D3). S1 measures fixed work, not fixed wall time:
`scr/001-s1-fixed-wall-is-load-bound.md`.

## Risks / Trade-offs

- [Two steps run at once and one starts many short processes] → the
  BEAM share is by reductions, the OS share by tree; a process loses at
  most its last 500 ms.
- [The readings cost CPU] → one table per 500 ms only while a step's
  OS port is live, read off the steps' path; the walk of the VM's
  processes is in-VM.
- [Another tool sets a port tracer on new ports] → the legacy trace
  session has one tracer per port; ports traced elsewhere are unseen,
  and a step whose ports go unseen counts its BEAM share only.

## Reuse record

- `Gatehouse.Tests.Watch.cpu_ms/1` (`ps` time parsing): adopted.
- `Gatehouse.Tests.Watch` tree sampling and its `{:lane_cpu, ms}`
  message: not adopted; it covers test lanes only (D1).
- `Gatehouse.Capped` group-leader membership: adopted for the reductions.
- `Gatehouse.Budget.peak_rss/2`: not adopted; it reads memory, not CPU.
- `:cpu_sup` from `os_mon`: not adopted; node-wide only, and `os_mon`
  is not a dependency.
- `/usr/bin/time`: not adopted (D1).
