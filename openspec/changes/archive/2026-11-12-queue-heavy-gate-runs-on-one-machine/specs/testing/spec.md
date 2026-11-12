## ADDED Requirements

### Requirement: `testing/FR-1181` - gate runs on one machine take a slot from one pool

A gate command a project's `mix.exs` wraps with `Gatehouse.GateSlot.alias/2`
SHALL hold one gate slot of the machine before Mix compiles anything for it,
and SHALL release it when the command returns, raises or its process dies,
with nothing left for anyone to kill or clean up. A slot SHALL be a listening
loopback port the command's own process holds, so the kernel frees it with
that process; there SHALL be no daemon. The pool SHALL hold
`GATEHOUSE_GATE_SLOTS` slots when that is a positive integer, and otherwise
the larger of 1 and the smaller of the schedulers over 4 and the free memory
over 6 GiB, read each time a command looks for a slot. A command marked heavy
SHALL take only the pool's first slots, all but one when the pool holds two
or more, so a light command finds a slot no heavy command holds. A command
that finds every slot it may take held SHALL print one line naming its label
and each holder's label, pid and directory, then wait with no time limit and
run once a slot frees. A command started by a holder, or inside a heavy run
(`testing/FR-935`), SHALL run at once and take no slot. The repository's
`mix precommit`, `mix prepush`, `mix test.lanes`, `mix test.affected`, its
lane sets, `mix openspec.check` and `mix gatehouse.handback` SHALL be wrapped;
`mix prepush`, `mix test.lanes` and `mix gatehouse.handback` as heavy.

#### Scenario: a free slot runs at once {#testing/FR-1181/S1}
- **WHEN** a command asks for a slot and one is free
- **THEN** it runs at once, and a command that raises still frees its slot

#### Scenario: a full pool waits and says for whom {#testing/FR-1181/S2}
- **WHEN** `GATEHOUSE_GATE_SLOTS` is 1, a holder runs, and a second command asks
- **THEN** the second prints one line naming the holder's label, pid and directory, waits, and runs once the holder is out

#### Scenario: a killed holder frees its slot {#testing/FR-1181/S3}
- **WHEN** the one holder is killed with `SIGKILL` while a command waits
- **THEN** the waiter runs at once, and nothing removed a file or killed a process for it

#### Scenario: a holder's children reuse its slot {#testing/FR-1181/S4}
- **WHEN** a holder of the only slot starts a command that asks for a slot, and a process inside a heavy run asks for one
- **THEN** each runs at once and takes no slot, and a process started by a dead holder waits like any other

#### Scenario: the pool size is configurable and derived {#testing/FR-1181/S5}
- **WHEN** `GATEHOUSE_GATE_SLOTS` is 2 and three commands ask, and again with it unset, 0 or not an integer
- **THEN** two run side by side and the third waits, and unset, 0 or not an integer give the larger of 1 and the smaller of schedulers over 4 and free GiB over 6

#### Scenario: a heavy command leaves one slot to light ones {#testing/FR-1181/S6}
- **WHEN** the pool holds 2 slots, one heavy command holds one, and a second heavy and a light command ask
- **THEN** the light command runs at once and the second heavy command waits for the first

#### Scenario: the slot comes before the compile {#testing/FR-1181/S7}
- **WHEN** a project's alias wraps `compile` and every slot is held
- **THEN** the alias prints its wait line and compiles nothing until a slot frees

#### Scenario: the repository's gate commands are wrapped {#testing/FR-1181/S8}
- **WHEN** the root `mix.exs` is read
- **THEN** `precommit`, `prepush`, `test.lanes`, `test.affected`, `test.contracts`, `test.tiers`, `test.live`, `openspec.check` and `gatehouse.handback` call `Gatehouse.GateSlot.alias/2`, and `prepush`, `test.lanes` and `gatehouse.handback` as heavy
