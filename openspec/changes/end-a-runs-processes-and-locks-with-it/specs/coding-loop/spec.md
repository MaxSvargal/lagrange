## ADDED Requirements

### Requirement: `coding-loop/FR-10320` - a task-gate scope ends with the run unit that started it

A user scope unit `Lagrange.Loop.Gate` starts for a local gate run SHALL be bound to the user unit the starting process runs in (`BindsTo=` and `After=` that unit), so stopping that unit, or its main process dying by any signal, stops the scope and every process in it. A task-gate attempt SHALL start its scope under a name no earlier attempt used, a retry included. A process outside a user unit SHALL start the scope unbound.

#### Scenario: a stopped run unit leaves no task-gate scope {#coding-loop/FR-10320/S1}
- **GIVEN** a run unit whose task gate runs in its scope with a forked grandchild
- **WHEN** the run unit is stopped
- **THEN** within 10 s no `lagrange-task-gate-` scope of it and no process of the gate remains

#### Scenario: a SIGKILLed run BEAM leaves no task-gate scope {#coding-loop/FR-10320/S2}
- **GIVEN** the same run unit
- **WHEN** its BEAM is killed with `SIGKILL`
- **THEN** within 10 s no `lagrange-task-gate-` scope of it and no process of the gate remains

### Requirement: `coding-loop/FR-10321` - a warm or slot lock is held by the kernel for its taker

`Lagrange.Loop.Warm.take_lock/1`, the lock of a warm key, of the seed scratch and of a pool's takes (`coding-loop/FR-446`, `coding-loop/FR-835`), SHALL be a `flock(1)` held for a port the taking Erlang process owns, released by `release_lock/1` or by the end of that process or of its OS process. At most one taker SHALL hold a lock at any instant. A lock file whose holder ended SHALL be taken whatever pid it names, and a pid it names SHALL NOT hold it. Prune SHALL spare a key whose lock the kernel holds.

#### Scenario: sixteen processes with killed holders never hold a lock at once {#coding-loop/FR-10321/S1}
- **GIVEN** a key's lock file naming a dead pid and 16 OS processes building the key 12 times each
- **WHEN** a holder is SIGKILLed while it holds the lock, 6 times
- **THEN** no process enters the build while another that was not killed is inside it

#### Scenario: a killed Erlang holder frees the lock {#coding-loop/FR-10321/S2}
- **GIVEN** a lock an Erlang process of this BEAM took
- **WHEN** that process is killed with `:kill`
- **THEN** another process takes the lock, and a lock file naming this BEAM's live pid with no holder is taken at once

### Requirement: `coding-loop/FR-10322` - a slot switch kills what the slot's last run unit left

`Lagrange.Loop.Slot.switch/4` run by a run unit SHALL record that unit's cgroup and its inode beside the slot (`<n>.cgroup`). Before it resets the slot, a switch SHALL kill every process of the recorded cgroup, of any account and wherever its working directory, when the cgroup is still the one recorded and is neither the switching process's own nor an ancestor of it, then stop the processes whose working directory lies in the slot (`coding-loop/FR-2043`).

#### Scenario: a process the last run left outside the slot is killed {#coding-loop/FR-10322/S1}
- **GIVEN** a run unit that switched the slot and left a process whose working directory is `/`
- **WHEN** another process switches the slot
- **THEN** within 5 s that process is gone and the switch returns `:ok`

### Requirement: `coding-loop/FR-10323` - claims of overlapping locks never both stand, and no claim reads FETCH_HEAD

`Lagrange.Loop.Claims.claim_all/4` SHALL read the live claims again after it pushed its refs and, when a change it did not hold before has locks that overlap another live claim, release the changes it newly took and return `{:refused, [{change, {:conflict, conflict}}]}`. Claims SHALL read `main` and a claim's object through a ref of the call's own, removed after, and SHALL neither read nor write `FETCH_HEAD`.

#### Scenario: two claimants of an overlapping lock at once {#coding-loop/FR-10323/S1}
- **GIVEN** two clones of one claims remote, and changes `a` and `b` that both lock `ops/lib/shared.ex`
- **WHEN** `lane/a` claims `a` in one clone and `lane/b` claims `b` in the other at once, 8 times
- **THEN** in no round do both claims pass or both stand

#### Scenario: FETCH_HEAD is left alone {#coding-loop/FR-10323/S2}
- **GIVEN** a root whose `FETCH_HEAD` holds another fetch's line and a claim whose head is not its base
- **WHEN** the claims are read, a held change is claimed and a free one is claimed
- **THEN** `FETCH_HEAD` is unchanged and no fetched ref remains
