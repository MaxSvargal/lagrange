## MODIFIED Requirements

### Requirement: `coding-loop/FR-419` - the loop starts gate VMs and coder turns on their seat's share

The loop SHALL start each gate check's `mix gatehouse.run` and each coder
turn with `GATEHOUSE_SEATS` set to the machine's limit of turns at once
and with `ERL_AFLAGS` holding the flags `testing/FR-1284` gives for one
unit, so the gate VM, its child VMs and every VM the coder starts from its
shell run on the seat's share. A gate check of a heavy run
(`testing/FR-935`) while the loop's environment sets
`GATEHOUSE_HOST_HEAVY_RUNS` (`testing/FR-1231`) SHALL instead start with
`GATEHOUSE_SEATS` set to that count and with the busy-wait flags and no
`+S` in `ERL_AFLAGS`, so the run and its test lanes share the host's cores
by the heavy runs. A value the loop's own environment already sets SHALL
be kept, and `GATEHOUSE_VM_SCHEDULERS=off` in that environment SHALL
leave `+S` out.

#### Scenario: a gate check and a turn carry the share {#coding-loop/FR-419/S1}
- **GIVEN** 16 online schedulers and a limit of 32 turns at once
- **WHEN** the loop runs a gate check through a stand-in `mix` and a turn through a stand-in agent CLI, each printing its environment
- **THEN** both print `GATEHOUSE_SEATS=32` and an `ERL_AFLAGS` holding `+S 2:2` and the busy-wait flags

#### Scenario: the off switch reaches the gate and the turn {#coding-loop/FR-419/S2}
- **GIVEN** `GATEHOUSE_VM_SCHEDULERS=off` in the loop's environment
- **WHEN** the loop runs the same gate check and turn
- **THEN** both print the busy-wait flags and no `+S`

#### Scenario: a heavy gate under a host bound takes the host's cores {#coding-loop/FR-419/S3}
- **GIVEN** 16 online schedulers, a limit of 12 turns at once and `GATEHOUSE_HOST_HEAVY_RUNS=1` in the loop's environment
- **WHEN** the loop runs a `prepush` and a `precommit` gate check through a stand-in `mix` printing its environment
- **THEN** the `prepush` prints `GATEHOUSE_SEATS=1` and an `ERL_AFLAGS` of the busy-wait flags with no `+S`, and the `precommit` prints `GATEHOUSE_SEATS=12` and `+S 2:2`
