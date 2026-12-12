## ADDED Requirements

### Requirement: `deployment/FR-2630` - the loops are first on a loop host's CPU

For every loop owner, the loop_host role SHALL write the `systemd --user` unit `loop.slice` with `CPUWeight` from
`lagrange_loop_watch_cpu_weight` (default 5000), above every other slice of the owner's user manager, with the memory
ceilings of `app.slice`, and for each loop unit the drop-in `10-loop-slice.conf` with `Slice=loop.slice`. A running loop
unit whose drop-in changed SHALL restart once onto it. The role SHALL write, under `lagrange_loop_slice_units` (default
`/etc/systemd/system`), the drop-in `user-<owner uid>.slice.d/10-lagrange-loop.conf` with `CPUWeight` from
`lagrange_loop_owner_cpu_weight` (default 1000), above the 100 of a pool lane account's slice, and SHALL run
`systemctl daemon-reload` when it changes. A second converge SHALL change nothing.

#### Scenario: the weights order loops, seats and pool lanes {#deployment/FR-2630/S1}
- **GIVEN** a converge of an owner's slices with the defaults
- **WHEN** the play runs twice
- **THEN** `loop.slice` weighs more than `prepush.slice`, `heavy.slice`, `app.slice`, `lagrange.slice` and the containers' `user.slice`, the owner's system slice drop-in weighs more than 100, the first run reloads the system manager and the second reports `changed=0`

#### Scenario: a loop unit runs in loop.slice {#deployment/FR-2630/S2}
- **GIVEN** a running loop unit
- **WHEN** a converge finds its drop-in in place, then one finds it edited by hand
- **THEN** the first restarts nothing; the second restores `Slice=loop.slice` and restarts the unit once
