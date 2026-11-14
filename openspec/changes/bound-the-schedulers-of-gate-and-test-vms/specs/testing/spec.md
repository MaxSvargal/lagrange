## ADDED Requirements

### Requirement: `testing/FR-1284` - gate and test VMs run on their seat's share of the cores

The gate and lane runners SHALL start every child VM with `+S N:N` in
`ERL_AFLAGS`, beside the busy-wait flags of `testing/FR-908`. N SHALL be
the seat's core share: the online schedulers over `GATEHOUSE_SEATS`
(1 when unset), over the budget's units for a test lane, rounded down
and at least 2. A `+S` the operator already set in `ERL_AFLAGS` SHALL be
kept and no second one added. `vm_schedulers: :off` in `.gatehouse.exs`,
or `GATEHOUSE_VM_SCHEDULERS=off`, SHALL leave `+S` out and keep the
busy-wait flags; `vm_schedulers: N` SHALL pin N. Releases SHALL NOT
carry `+S`.

#### Scenario: the share follows the seats and the units {#testing/FR-1284/S1}
- **WHEN** the child env is built for 16 online schedulers with `GATEHOUSE_SEATS=32` and 3 units, then with `GATEHOUSE_SEATS=4` and 1 unit, then with no `GATEHOUSE_SEATS` and 2 units
- **THEN** `ERL_AFLAGS` holds `+S 2:2`, then `+S 4:4`, then `+S 8:8`, each time with the busy-wait flags once

#### Scenario: an operator's value is kept {#testing/FR-1284/S2}
- **WHEN** the child env is built with `ERL_AFLAGS` already holding `+S 6:6`
- **THEN** `ERL_AFLAGS` holds `+S 6:6` once and no other `+S`

#### Scenario: the setting turns the bound off {#testing/FR-1284/S3}
- **WHEN** the child env is built with `vm_schedulers: :off`, then with `GATEHOUSE_VM_SCHEDULERS=off` and no setting, then with `vm_schedulers: 3`
- **THEN** the first two hold the busy-wait flags and no `+S`, and the third holds `+S 3:3`
