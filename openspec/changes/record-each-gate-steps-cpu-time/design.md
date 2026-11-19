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

### D1. OS processes: the tree sum `Watch` already computes

`Watch.run/3` sends its tree sum to the step that started it, as it
sends `{:lane_cpu, ms}` to the lane runner today; `counted/3` collects
those messages while the step runs. A port started outside `Watch`
(credo, dialyzer) is read the same way through `Watch.usage/1` once at
the port's exit. A process that ends between samples loses at most its
last second, the bound `testing/FR-1242` already accepts.

Alternative: `/usr/bin/time` around each command. Rejected: it reports
the largest process, not the tree, as `size-local-gate-slots-by-measured-peak`
measured, and its flags differ on macOS and Linux.

### D2. The BEAM's share by reductions

`counted/3` reads the VM's own CPU (`:os.cmd` of `ps -o time= -p` on
the VM's pid, once per step start and end) and the reductions of the
step's process group (`Process.info(pid, :reductions)` summed over the
processes sharing its group leader, the set `Gatehouse.Capped` already
walks). The VM's CPU delta during the step is shared among the steps
that ran in that window by their reduction deltas. On a gate that runs
one step at a time the share is the whole delta.

Alternative: scheduler wall time per scheduler. Rejected: it gives busy
time per scheduler, not per step.

### D3. Missing means unmeasured

A step that ended by its heap cap, a reader that failed, or a platform
without `ps` writes no `cpu_s`. Readers show `not collected`
(`monitoring-console/FR-004`), so a 0 is never a guess.

### D4. Enforcement

`testing/FR-1377/S1` and `S2` run a fixture gate with a busy-children
step and a sleeping step in `packages/gatehouse/test/gatehouse/step_cpu_test.exs`
and read the `gate_step` events back.

## Risks / Trade-offs

- [Two steps run at once and one starts many short processes] → the
  BEAM share is by reductions, the OS share by tree; the sum stays
  within a second of the truth per process.
- [The extra `ps` call per step costs time] → two calls per step, about
  10 ms each, under 1 % of a precommit.

## Reuse record

- `Gatehouse.Tests.Watch` tree sampling and its `{:lane_cpu, ms}`
  message: adopted.
- `Gatehouse.Capped` group-leader walk: adopted for the reductions.
- `Gatehouse.Budget.peak_rss/2`: not adopted; it reads memory, not CPU.
- `:cpu_sup` from `os_mon`: not adopted; node-wide only, and `os_mon`
  is not a dependency.
- `/usr/bin/time`: not adopted (D1).
