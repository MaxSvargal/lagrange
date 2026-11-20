## ADDED Requirements

### Requirement: `coding-loop/FR-561` - each seat keeps its lanes coding and narrows only under load

The watch of a seat SHALL hold as many running loops as its host profile's
`lanes` (`coding-loop/FR-140`) while startable work exists. A profile MAY set
`lanes_min`, default `lanes`. While the load net of steal is over the seat's
bound (`coding-loop/FR-523`), the watch SHALL lower its target by one per tick,
not below `lanes_min`, and start nothing above the lowered target; after 10
minutes under the bound it SHALL raise the target by one per tick back to
`lanes`. It SHALL never stop a running loop to meet a lowered target. A change
claimed by another seat SHALL not be started.

#### Scenario: a seat under target starts work {#coding-loop/FR-561/S1}
- **GIVEN** a profile with `lanes` 7 and `lanes_min` 5, 4 running loops, 5 startable changes, and the load under the bound
- **WHEN** the watch ticks
- **THEN** it starts 3 loops and records the target 7

#### Scenario: load narrows and calm widens {#coding-loop/FR-561/S2}
- **GIVEN** the profile of S1 with 7 running loops and the load over the bound for 3 ticks
- **WHEN** two loops end, then the load stays under the bound for 10 minutes
- **THEN** the target falls to 5 and no loop starts while it is over, no running loop is stopped, and after the 10 minutes the target rises by one per tick to 7 and loops start to fill it

#### Scenario: a change claimed elsewhere is not started {#coding-loop/FR-561/S3}
- **GIVEN** a seat under target and one startable change claimed by the server's loop
- **WHEN** the local watch ticks
- **THEN** it does not start that change

### Requirement: `coding-loop/FR-562` - `metrics` shows each seat's coding share and its idle time by cause

`mix lagrange.loop metrics` SHALL show per seat and day the coding share (the
slot-minutes in which a coder, reviewer or per-task check ran, over the
target's slot-minutes) and the idle slot-minutes by cause: `no_work` (nothing
startable), `load`, `hold`, `gate_wait`, `land_wait`, `ask`, `dependency`,
`claim` and `limit`. Each idle minute SHALL count under one cause, the first
of that order that applied.

#### Scenario: the share and the causes {#coding-loop/FR-562/S1}
- **GIVEN** a seat with target 2 for 60 minutes, one loop coding all 60, and the other lane empty 40 minutes with nothing startable and 20 minutes on a parked ask
- **WHEN** `mix lagrange.loop metrics` runs for that hour
- **THEN** it shows a coding share of 50%, 40 idle slot-minutes under `no_work` and 20 under `ask`

### Requirement: `coding-loop/FR-563` - the steward refills a seat below its target

When a seat has run below its target for `refill_after` minutes (default 10)
with the cause `no_work`, `ask` or `dependency`, the steward SHALL run the
refill entries its policy lists (`coding-loop/FR-365`), in the policy's
order, until the seat would be at target or no entry applies. Each act SHALL
be one decision-log row naming the seat, the cause and the slots it fills,
inside the steward's budget (`coding-loop/FR-367`) and deny list
(`coding-loop/FR-368`). A held steward SHALL refill nothing.

#### Scenario: an answerable ask refills a lane {#coding-loop/FR-563/S1}
- **GIVEN** a seat one below target for 12 minutes with cause `ask`, and a policy whose refill entry answers that ask with an option the policy lists
- **WHEN** the steward's pass runs
- **THEN** it answers the ask, writes one decision-log row naming the seat, the cause `ask` and 1 slot, and the watch's next tick starts the run

#### Scenario: no refill before the delay {#coding-loop/FR-563/S2}
- **GIVEN** the seat of S1 below target for 5 minutes
- **WHEN** the steward's pass runs
- **THEN** it acts on no refill entry

### Requirement: `coding-loop/FR-564` - a seat that cannot be refilled raises one item

When a seat has run below its target for `alert_after` minutes (default 30)
and no refill entry applies, the loop SHALL open one inbox item for that seat
naming the top cause by idle slot-minutes, the minutes, and the one decision
that would fill the most slots with what it would start. It SHALL not open a
second item while the first is open, and SHALL close it when the seat is
back at target.

#### Scenario: one item names the decision that fills most {#coding-loop/FR-564/S1}
- **GIVEN** a seat 3 below target for 35 minutes with cause `dependency`, no refill entry that applies, and draft `x` that 3 ready changes depend on
- **WHEN** the watch ticks twice
- **THEN** the inbox holds one item for the seat, naming `dependency`, the minutes, and approving `x` as the decision that would start 3 changes

#### Scenario: the item closes at target {#coding-loop/FR-564/S2}
- **GIVEN** the item of S1, and `x` approved
- **WHEN** the watch starts the 3 changes and ticks again
- **THEN** the item is closed
