## ADDED Requirements

### Requirement: `deployment/FR-12308` - a landing starts on the first check host with room

Where a loop host names more than one check host, a run of class `land` that none took SHALL ask each of them again at
every poll, the primary first, and never with `--wait`, in place of what `deployment/FR-12302` says of the first host.
The lane gate SHALL answer an attached landing that carries a ticket (`deployment/FR-12262`) and no `--wait` at once,
with exit 75 and its place, whether seats or the host refuse it. While such a ticket is renewed within
`LANE_GATE_TICKET_S`, it SHALL hold back the lane claims of its repository, and those of the account's other
repositories where the host refused it, as an attached landing that waits there does (`coding-loop/FR-2229`,
`deployment/FR-12302`), the latter for at most `LANE_GATE_LAND_HOLD_S` from the ticket's arrival. The time a claim
waits inside a check host SHALL count to `LAGRANGE_MIX_MAX_WAIT_S`, and a run with no check host SHALL wait for room
within the same bound.

#### Scenario: the first host has no free seat {#deployment/FR-12308/S1}
- **GIVEN** a landing whose first check host keeps its one seat busy, and a second host refusing for its load
- **WHEN** the load of the second host falls
- **THEN** the landing runs there while the first host's seat is still held; until then a lane claim on either host exits 75 with `a landing check waits for the next free seat and goes first`, and after it the landing's place on the first host is gone

#### Scenario: the first host is busy {#deployment/FR-12308/S2}
- **GIVEN** the landing of S1 with a free seat on the first host, whose load refuses it for good
- **WHEN** the load of the second host falls
- **THEN** the landing runs there, and the lane claims yield as in S1

#### Scenario: the hold on another repository is bounded {#deployment/FR-12308/S3}
- **GIVEN** a ticket of a landing of `demo` whose last refusal ends with `the host is busy`
- **WHEN** a lane claim of `other`, the same account's, arrives
- **THEN** it exits 75 with `a landing of demo waits for the host and goes first`; with a ticket not renewed for longer than `LANE_GATE_TICKET_S`, or one older than `LANE_GATE_LAND_HOLD_S`, it is not refused for that landing

#### Scenario: no check host and no room {#deployment/FR-12308/S4}
- **GIVEN** a loop host with no check host whose CPU is at its ceiling, and `LAGRANGE_MIX_MAX_WAIT_S=1`
- **WHEN** `mix test` runs
- **THEN** it says that it waits for room, and exits 75 with `waited N s for room here; stopped`
