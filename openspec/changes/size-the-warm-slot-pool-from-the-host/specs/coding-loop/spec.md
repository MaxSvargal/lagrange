## ADDED Requirements

### Requirement: `coding-loop/FR-581` - the warm-slot pool is sized from the host, with the profile value as a cap

The size of the warm-slot pool of `coding-loop/FR-447` SHALL be the smaller
of the online cores and the memory the pool may use divided by the per-slot
memory of `coding-loop/FR-582`, rounded down and at least 1. The memory the
pool may use SHALL be the smaller of the run slice's `MemoryMax` (else the
host's total memory, as `coding-loop/FR-321` reads it) and the memory free
now plus the per-slot memory times the slots held now. When the host profile
sets `slots`, the size SHALL be the smaller of that value and the derived
one; `slots: 0` SHALL keep a cold worktree per loop. The size SHALL be read
each time a loop takes a slot and each time the watch decides a start. A
size below the slots held SHALL NOT take a held slot back.

#### Scenario: the host gives the size {#coding-loop/FR-581/S1}
- **GIVEN** a profile with no `slots`, 16 cores, a run slice of 28 GiB, 20 GiB free with no slot held, and a per-slot memory of 3 GiB
- **WHEN** a loop asks the pool for its size
- **THEN** the size is 6

#### Scenario: the profile value caps it {#coding-loop/FR-581/S2}
- **GIVEN** the host of S1 and a profile with `slots: 4`
- **WHEN** a loop asks the pool for its size
- **THEN** the size is 4 and the derived value read beside it is 6

#### Scenario: held slots count back their memory {#coding-loop/FR-581/S3}
- **GIVEN** the host of S1 with 5 slots held and 8 GiB free
- **WHEN** a loop asks the pool for its size
- **THEN** the size is 7, the smaller of 16 cores, 28 GiB over 3 GiB, and 8 GiB plus 15 GiB over 3 GiB

### Requirement: `coding-loop/FR-582` - a slot's memory is the measured peak of the last runs

When the watch sees a loop's run unit end, it SHALL read the unit's
`MemoryPeak` and write it in bytes as `peak_memory` on the loop's
`loop_ended` event, or on the `orphaned` event of `coding-loop/FR-273` when
the loop recorded no end. The per-slot memory SHALL be the median
`peak_memory` of the repository's last 5 recorded runs times 1.5, rounded up
to 0.5 GiB. With fewer than 3 recorded runs it SHALL be the profile's
`run_memory`. A unit whose peak cannot be read SHALL record no
`peak_memory`.

#### Scenario: the median of the last five {#coding-loop/FR-582/S1}
- **GIVEN** six recorded runs of the repository with peaks of 1.0, 1.2, 1.3, 2.1, 2.6 and 2.8 GiB, oldest first
- **WHEN** the per-slot memory is read
- **THEN** it is 3.5 GiB, the median 2.1 GiB of the last five times 1.5 rounded up to 0.5 GiB

#### Scenario: too few runs keep the default {#coding-loop/FR-582/S2}
- **GIVEN** two recorded runs and a profile `run_memory` of 2 GiB
- **WHEN** the per-slot memory is read
- **THEN** it is 2 GiB

#### Scenario: an ended unit records its peak {#coding-loop/FR-582/S3}
- **GIVEN** a run unit that ended and an injected `systemctl` that reads its `MemoryPeak` as 1932735283
- **WHEN** the watch records the loop's end
- **THEN** its `loop_ended` event holds `peak_memory` 1932735283

### Requirement: `coding-loop/FR-583` - the watch starts no loop into a full pool

Before it starts a loop, the watch SHALL count the free slots of the pool:
the size of `coding-loop/FR-581` less the slots held. With no free slot it
SHALL start no loop for the change, and the change's wait line SHALL read
`waiting: warm slots N of N held`. A loop that still finds the pool full
when it takes a slot SHALL wait as `coding-loop/FR-447` says.

#### Scenario: a full pool holds the start {#coding-loop/FR-583/S1}
- **GIVEN** a pool of size 2 with 2 slots held by live loops, and one startable change under the turn limit
- **WHEN** the watch ticks
- **THEN** no unit is started, and the change's wait line reads `waiting: warm slots 2 of 2 held`

#### Scenario: a freed slot starts it {#coding-loop/FR-583/S2}
- **GIVEN** the watch of S1 after one of the loops returned its slot
- **WHEN** the watch ticks
- **THEN** it starts one loop for the change

### Requirement: `coding-loop/FR-584` - status shows the pool's derived size against its cap

`mix lagrange.loop status` SHALL print, in its profile block, the pool's
size, the derived value of `coding-loop/FR-581` with its inputs (cores, the
memory the pool may use, the per-slot memory and whether it is measured or
the default), the cap and its `slots_reason` when the profile sets them, and
the slots held. While the cap is below the derived value, `status` SHALL
print one line beginning `warning:` that names the cap, the derived value
and the profile file. `--json` SHALL carry the same values under `pool`.

#### Scenario: a cap below the host {#coding-loop/FR-584/S1}
- **GIVEN** the host of `coding-loop/FR-581/S2` with 3 slots held and no `slots_reason`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** the profile block reads size 4, derived 6 with 16 cores, 28 GiB and 3 GiB measured, cap 4 and 3 held, and one `warning:` line names the cap 4, the derived 6 and the profile file
