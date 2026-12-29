## Context

A gate's steps run in one VM, each through `Gatehouse.Capped.run/3` in a process with a group leader of its own. The
heap cap there is per process, so a step of many small processes passes it and meets only the VM's watchdog.

## Goals / Non-Goals

**Goals:** a full check that always names its red steps.

**Non-Goals:** a second memory limit, or a new setting.

## Decisions

- D1: `Capped.run/3` names each sampled step to `Gatehouse.Ceiling`, and the watchdog kills by group leader. The gate
  then exits 1 with a failed step, so `lagrange-prepush`, which repeats a run on 75 and 137 only, neither repeats it
  nor writes `lost`. The script does not change.
- D2: the message does not use the halt report's words `over its ceiling of`, which `Lagrange.Loop.Verdict` reads as a
  harness fault and runs again.
- D3: 8 schedulers for whole-tree Credo. 16 is 21 s faster and holds 589 MB more; 4 saves 102 MB and takes 148 s more.
- D4: a child VM, since the scheduler count is the only bound Credo follows and it belongs to a whole VM.

## Risks / Trade-offs

- Binary and ets memory have no owner by group leader, so with several steps running the largest by process memory is
  killed, which may not be the one whose tables grew. A VM still over its ceiling loses the next step, then halts.
- The child loads the project's runtime config of the gate's environment, as `mix eval` does.
- The gate's VM and Credo's child each have the ceiling, as the test lanes' VMs do. The seat's cgroup bounds the sum.

## Forward review

### Related changes

- `count-a-vm-ceiling-halt-as-the-trees-red` names a halt of a test lane's VM. This change covers the gate's own VM.
- `keep-every-gate-verdict-and-class-each-log-once` modifies `verification/FR-1179`. This change adds requirements beside it.

### Options

Two-way door: both parts are inside `gatehouse` and store nothing.

### Load and time budget

Whole-tree Credo over RESHER took 191 s at 8 schedulers, against 243 s at 32 and 170 s at 16. The watchdog keeps its sample every 500 ms.

### Complexity

One message to the existing watchdog, one kill by group leader and one child VM. No new module and no setting.

### Resource bounds

No ceiling is raised. The gate's VM and Credo's child each have it, and the seat's cgroup bounds their sum.

### Recursion and re-entry

The watchdog starts once per VM. A step it killed is red and is not started again; a VM still over its ceiling loses its next step and halts when none is left.

### Failure and degraded mode

With no step to kill the VM halts with status 137, as before. The step killed is the one whose processes hold the most, which may not be the one whose tables grew.

### Security and tenancy

None: no new input is read and no tenant data is involved.

### Public interface

A killed step reads as a failed step and the gate exits 1 where it ended with 137. `GATEHOUSE_VM_CEILING` keeps its meaning.

### Observability

The failed step's text names what the VM held, the ceiling and the step's own share, split into processes, binary and ets.

### Second and third step

None planned. If ets growth picks the wrong step, the tables need an owner per step.
