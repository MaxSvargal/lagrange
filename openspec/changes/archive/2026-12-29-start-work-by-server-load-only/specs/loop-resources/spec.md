## REMOVED Requirements

### Requirement: `coding-loop/FR-412` - a new turn waits while the machine's load is over a bound

**Reason**: the bound of `load_per_core` times the cores, and the start it grants a machine with no turn running, are replaced by the room rule of `coding-loop/FR-1922`.

**Migration**: none; the profile key `load_per_core` stays for the gate's route floor (`coding-loop/FR-723`).

### Requirement: `coding-loop/FR-413` - a running proof lowers the bound for new turns

**Reason**: the room rule of `coding-loop/FR-1922` has no halving; a proof shows in the load it reads.

**Migration**: none.

## MODIFIED Requirements

### Requirement: `coding-loop/FR-673` - a light gate check waits for a heavy run on the machine

Before it starts a gate check that is not a heavy run (`testing/FR-935`) on
its own machine, the loop SHALL read the one-minute load net of steal
(`coding-loop/FR-523`) and the machine's cores. While a proof runs or a heavy
run is aged (`coding-loop/FR-605`), and the load is over half of
`load_per_core` times the cores, the check SHALL NOT start: the loop SHALL
print once that it waits, with the load and the bound, and read again every
minute. A proof runs while a `prepush.slice` unit of any account on the
machine is active. On Linux the loop SHALL read the units from the cgroup tree
every account may read; where that tree is missing it SHALL ask its own
account's user manager. The check SHALL start once the load falls to the
bound, once no heavy run is there, or after 30 minutes of waiting. A heavy
gate, a check on a verify host and a `nil` `load_per_core` SHALL NOT wait. A
running check SHALL NOT be stopped.

#### Scenario: a light check waits for the heavy run's load {#coding-loop/FR-673/S1}
- **GIVEN** 4 cores, load 5.0, `load_per_core` 2.0 and an active proof unit
- **WHEN** the loop would start a `precommit` check
- **THEN** it does not start it while the load stays over 4, and starts it on the first reading at 3.0

#### Scenario: only a heavy run on the machine holds a check {#coding-loop/FR-673/S2}
- **GIVEN** load 50 on 4 cores and no proof unit, or load 5.0 on 4 cores and an aged heavy run
- **WHEN** the loop would start a `precommit` check
- **THEN** with no heavy run it starts at once, and with the aged run it waits until the run is no longer aged

#### Scenario: a check waits at most 30 minutes {#coding-loop/FR-673/S3}
- **GIVEN** 16 cores, load 40 and an active proof unit that stay so
- **WHEN** the loop would start a `precommit` check
- **THEN** it reads the load 30 times a minute apart and then starts the check

#### Scenario: a heavy or remote check never waits {#coding-loop/FR-673/S4}
- **GIVEN** 16 cores, load 40 and an active proof unit
- **WHEN** the loop starts a `prepush` check, a `precommit` check on a verify host, or a check with `load_per_core` nil
- **THEN** each starts at once

#### Scenario: a proof of another account counts {#coding-loop/FR-673/S5}
- **GIVEN** a cgroup tree whose only `prepush.slice` unit belongs to another account's user manager
- **WHEN** the loop reads whether a proof runs
- **THEN** it reads true, and with no unit under any `prepush.slice` it reads false
