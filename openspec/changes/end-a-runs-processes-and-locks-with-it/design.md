## Context

`~/manual/review-1219/slots-env.md` (2026-12-19), sections 2, 5 and 8: defects D3 (task-gate scopes), D4 (`Slot.stop_inside`), D5 (`Warm.take_lock`), D9 (`FETCH_HEAD`) and D10 (claim overlap), and the structural fixes F3, F4, F7 and F8 it proposes. Each was read from code; each task below first reproduces it with a test that is red on the base.

## Evidence

- The review's section 5 lists task-gate scopes, `take.lock` files with a reused or dead pid, and pool-user processes in a slot among what survives a loop restart.
- `incidents.md` of the same review ranks orphan processes (class 11) and double owners (class 12) among the 19 incident classes of the month.

## Goals / Non-Goals

Goals: no process a run unit started outlives the unit; no two owners of a slot, a warm lock or a claimed lock path. Non-goals: as the proposal.

## Decisions

- D1 Scope binding over an `ExecStopPost` sweep. `BindsTo=<own unit>` makes systemd stop the scope whenever the run unit leaves the active state, the BEAM SIGKILLed included, with no code of ours on that path. The own unit is the last `.service` or `.scope` under `user@<uid>.service` in `/proc/self/cgroup`; outside a user unit no binding is added. A scope name takes a random suffix per attempt.
- D2 `cgroup.kill` over signals. A pool user's process is in the run unit's cgroup (sudo does not move it), which the loop's account owns; writing `cgroup.kill` kills every process in it whatever its uid, where `kill(2)` gets `EPERM`. The switch records `<inode> <path>` of its own cgroup only when it runs in a run unit (`LAGRANGE_LOOP_RUN`), never the watch's, and the next switch kills that cgroup only when the inode still matches and it is neither its own nor an ancestor of it.
- D3 `flock(1)` over a pid file (review F4). `flock -n FILE sh -c 'echo held; read x'` under a port of the taking process: the port closes when the process ends, however, and the kernel drops the lock. Release writes a newline and waits for the exit, so a take right after a release finds it free. The file stays; prune asks the kernel whether a key is held.
- D4 A second read after the push over lock refs (review F8). Lock refs pushed atomically would need their own lapse and cleanup; a read after the push needs neither. Of two racing newcomers each may see the other and both drop: safe, and the next tick retries. A claimant that held its change before keeps it.
- D5 A fetch into a ref of the call's own, `--no-write-fetch-head`, removed after, for `main` and for a claim blob.

## Risks / Trade-offs

- `flock(1)` is util-linux: a host without it cannot take a warm or slot lock. Every loop host is Linux.
- Both newcomers of a race refusing delays both by a tick.
- `BindsTo=` on a scope needs a user manager that accepts dependencies on transient units (systemd 236 and later; 178 runs 255).

## Forward review

### Related changes

`hold-every-pid-lock-by-pid-and-start-time` (approved) moves the warm build's `kill -0` onto `Gatehouse.PidLock`; this change removes that pid check from `Warm` instead, so its task 1.3 has one holder fewer. `reap-a-cancelled-runs-process-group` (in progress) covers muontrap children, not scopes.

### Options

Two-way door: each fix is local to its module and reverts alone. F3's `ExecStopPost` sweep alone misses a scope started after the sweep ran; binding covers both.

### Load and time budget

One `flock` process per held lock; one extra claims read per newly taken claim.

### Complexity

Constant per take, switch and claim.

### Resource bounds

The lock files and `<n>.cgroup` are one line each, one per key or slot.

### Recursion and re-entry

A process that takes a lock it holds is `:busy`, as before.

### Failure and degraded mode

Without a user manager, scopes are not used (`TaskGate.scope/1` is nil) and the run unit's cgroup holds the gate. Without `cgroup.kill` (cgroup v1) the switch keeps its cwd stop.

### Security and tenancy

`cgroup.kill` is written only for a cgroup a run unit of this account recorded.

### Public interface

`Warm.release_lock/1`, `Gate.own_unit/0`, `IdClaims.fetched/3`.

### Observability

The switch logs the cgroup it killed.

### Second and third step

Review F1 (one spawn helper with deadlines) would carry the scope binding to every spawn.

### Grounding

`slots-env.md` D3, D4, D5, D9, D10; `systemd.unit(5)` `BindsTo=`; `cgroups(7)` `cgroup.kill`; `flock(1)`.
