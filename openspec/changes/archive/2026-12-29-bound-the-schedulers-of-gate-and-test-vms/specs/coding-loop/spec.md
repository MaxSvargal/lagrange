## ADDED Requirements

### Requirement: `coding-loop/FR-419` - the loop starts gate VMs and coder turns on their seat's share

The loop SHALL start each gate check's `mix gatehouse.run` and each coder
turn with `GATEHOUSE_SEATS` set to the machine's limit of turns at once
and with `ERL_AFLAGS` holding the flags `testing/FR-1284` gives for one
unit, so the gate VM, its child VMs and every VM the coder starts from its
shell run on the seat's share. A value the loop's own environment already
sets SHALL be kept, and `GATEHOUSE_VM_SCHEDULERS=off` in that environment
SHALL leave `+S` out.

#### Scenario: a gate check and a turn carry the share {#coding-loop/FR-419/S1}
- **GIVEN** 16 online schedulers and a limit of 32 turns at once
- **WHEN** the loop runs a gate check through a stand-in `mix` and a turn through a stand-in agent CLI, each printing its environment
- **THEN** both print `GATEHOUSE_SEATS=32` and an `ERL_AFLAGS` holding `+S 2:2` and the busy-wait flags

#### Scenario: the off switch reaches the gate and the turn {#coding-loop/FR-419/S2}
- **GIVEN** `GATEHOUSE_VM_SCHEDULERS=off` in the loop's environment
- **WHEN** the loop runs the same gate check and turn
- **THEN** both print the busy-wait flags and no `+S`
