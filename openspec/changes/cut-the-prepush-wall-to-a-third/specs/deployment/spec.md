## ADDED Requirements

### Requirement: `deployment/FR-2307` - the fleet authorizes every host whose gates route to a check host

`LagrangeHost.Fleet.derive/2` (`deployment/FR-478`) SHALL count as a client of a check host C every other row R, of any
role, whose `checks:` names C, and every row of role `:loop` with no `checks:` that shares a product with C. C's
`authorized` SHALL hold each client's `fleet_key` prefixed `restrict`, and each client's `check_hosts` SHALL name C with
the products they share, so the `lagrange-mix` (`deployment/FR-1676`) and the prepush route of a check-only host that
routes to C are derived like a loop host's. A row whose `checks:` names a host the fleet lists as no check host, or a row
with `checks:` and no recorded `fleet_key`, SHALL be refused, naming the row and, for the missing key, `mix host.fleet
add`, which records it (`deployment/FR-481`). A row of role `:check` with no `checks:` SHALL derive as before.

#### Scenario: a check-only host that routes to the CI host is its client {#deployment/FR-2307/S1}
- **GIVEN** rows `dev` (loop: lagrange, resher), `ci` (check: lagrange, resher) and `ovf` (check: lagrange, resher, `checks: ["ci"]`), each with a `fleet_key`
- **WHEN** the values of `ci` and `ovf` are derived
- **THEN** `ci`'s `authorized` holds `restrict` with the keys of `dev` and `ovf`, and `ovf`'s `check_hosts` names `ci` for lagrange and resher

#### Scenario: a routing row with no fleet key is refused {#deployment/FR-2307/S2}
- **GIVEN** the rows of S1 with `ovf`'s `fleet_key` missing
- **WHEN** the fleet is read
- **THEN** it is refused naming `ovf` and `mix host.fleet add`

#### Scenario: a check host without checks derives as before {#deployment/FR-2307/S3}
- **GIVEN** the rows of S1 with `ovf`'s `checks:` removed
- **WHEN** the values of `ci` and `ovf` are derived
- **THEN** `ci`'s `authorized` holds `dev`'s key only and `ovf` has no `check_hosts`

### Requirement: `deployment/FR-2308` - a check host keeps a heavy seat free for a landing

The heavy queue of `mix gatehouse.heavy` SHALL admit a run whose `GATEHOUSE_HEAVY_CLASS` is `lane` or unset only while,
after its admission, at least `GATEHOUSE_HEAVY_LAND_SEATS` of the host's `GATEHOUSE_HEAVY_SEATS` heavy seats stay
free, default 1; a value at or above the seat count SHALL count as the seat count less one. A run of class `main` or
`land` (`coding-loop/FR-1970`) SHALL take any free heavy seat. A lane run held for the kept seats SHALL stay queued in
its order with the reason "N heavy seats kept for landings", and `heavy status` SHALL name the kept seats. The
`loop_host` role SHALL render `GATEHOUSE_HEAVY_LAND_SEATS` from `lagrange_loop_lane_gate_land_seats`, the setting that
keeps lane-gate seats for landings.

#### Scenario: a landing's prepush starts while lane prepushes fill the other seats {#deployment/FR-2308/S1}
- **GIVEN** 3 heavy seats, `GATEHOUSE_HEAVY_LAND_SEATS=1`, two lane runs admitted and a third lane run queued
- **WHEN** a run of class `land` is queued after it
- **THEN** the land run is admitted at once, and the third lane run stays queued naming "1 heavy seats kept for landings" until a lane run ends

#### Scenario: the kept seats never take every seat {#deployment/FR-2308/S2}
- **GIVEN** 2 heavy seats, `GATEHOUSE_HEAVY_LAND_SEATS=5` and no run admitted
- **WHEN** two lane runs are queued
- **THEN** the first is admitted and the second waits, naming 1 kept seat
