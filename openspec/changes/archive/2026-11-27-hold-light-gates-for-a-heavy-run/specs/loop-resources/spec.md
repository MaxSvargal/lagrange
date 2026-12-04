## MODIFIED Requirements

### Requirement: `coding-loop/FR-413` - a running proof lowers the bound for new turns

While a `prepush.slice` unit of any account on the machine is active, the
bound of `coding-loop/FR-412` SHALL be half its value. On Linux the loop
SHALL read the units from the cgroup tree every account may read, so a proof
of one product's account halves the bound of every loop on the host; where
that tree is missing it SHALL ask its own account's user manager.

#### Scenario: a proof halves the bound {#coding-loop/FR-413/S1}
- **GIVEN** 4 cores, load 5.0, a running turn, a free slot and an active proof unit
- **WHEN** the loop ticks
- **THEN** no turn starts (bound 4), and with no proof unit one starts (bound 8)

#### Scenario: a proof of another account counts {#coding-loop/FR-413/S2}
- **GIVEN** a cgroup tree whose only `prepush.slice` unit belongs to another account's user manager
- **WHEN** the loop reads whether a proof runs
- **THEN** it reads true, and with no unit under any `prepush.slice` it reads false

## ADDED Requirements

### Requirement: `coding-loop/FR-673` - a light gate check waits for a heavy run on the machine

Before it starts a gate check that is not a heavy run (`testing/FR-935`) on
its own machine, the loop SHALL read the load as `coding-loop/FR-412` does.
While a proof runs (`coding-loop/FR-413`) or a heavy run is aged
(`coding-loop/FR-605`), and the load is over the bound they halve, the check
SHALL NOT start: the loop SHALL print once that it waits, with the load and
the bound, and read again every minute. The check SHALL start once the load
falls to the bound, once no heavy run is there, or after 30 minutes of
waiting. A heavy gate, a check on a verify host and a `nil` `load_per_core`
SHALL NOT wait. A running check SHALL NOT be stopped.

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
