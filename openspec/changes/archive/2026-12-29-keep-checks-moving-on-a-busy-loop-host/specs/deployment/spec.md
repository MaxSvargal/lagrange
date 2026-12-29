## REMOVED Requirements

### Requirement: `deployment/FR-294` - a prepush proof runs ahead of the loop's work, and both have a memory ceiling

**Reason**: the ten-to-one weight starved the loop's checks; the requirement returns below under its new title with even shares.
**Migration**: none; a converge writes the new weights.

## ADDED Requirements

### Requirement: `deployment/FR-294` - a prepush proof shares the CPU evenly with the loop's work, and both have a memory ceiling

For every loop owner, the loop_host play SHALL write the `systemd --user` unit `prepush.slice` with `CPUWeight=100` and `IOWeight=100`, and the drop-in `app.slice.d/10-lagrange.conf` with `CPUWeight=100` and `IOWeight=100`, so a prepush proof and the loop's units and attended `systemd-run --user` runs share a contested CPU evenly. The proof slice's name SHALL hold no `-`, so it sits beside `app.slice` and not under it. Both files SHALL carry `MemoryHigh` and `MemoryMax` from the role's defaults: the proof slice's fits the most test lanes the gate's budget runs on the host, and `app.slice`'s leaves room for the system and a proof when a process in it runs away. When either file changes, the play SHALL reload the owner's user manager. `lagrange-prepush` SHALL start its unit in `prepush.slice`. A second converge SHALL change nothing.

#### Scenario: the converge weighs the proof evenly with the loop's work {#deployment/FR-294/S1}
- **GIVEN** a repository row marked `prepush: true` that the owner works in
- **WHEN** the loop play converges, and then converges again
- **THEN** the owner's `prepush.slice` holds `CPUWeight=100` and `IOWeight=100`, `app.slice.d/10-lagrange.conf` holds `CPUWeight=100` and `IOWeight=100`, the proof slice's name holds no `-`, and the second converge reports no change

#### Scenario: a prepush unit starts in the proof slice {#deployment/FR-294/S2}
- **GIVEN** the converged account
- **WHEN** `lagrange-prepush` starts a proof of a branch
- **THEN** it calls `systemd-run --user` with the unit `lagrange-prepush-<short>` and `--slice=prepush.slice`

#### Scenario: both slices carry a memory ceiling {#deployment/FR-294/S3}
- **GIVEN** the role's memory defaults, and separately an owner with no repository marked `prepush: true`
- **WHEN** the loop play converges
- **THEN** `prepush.slice` holds the proof's `MemoryHigh` and `MemoryMax`, `app.slice.d/10-lagrange.conf` holds the loop's `MemoryHigh` and `MemoryMax`, and the owner without a prepush repository still gets the drop-in with the loop's ceiling

### Requirement: `deployment/FR-2306` - every VM of a loop account runs with busy-wait off

For every loop owner, the loop_host play SHALL write
`~/.config/environment.d/62-lagrange-busy-wait.conf` holding
`ERL_AFLAGS=+sbwt none +sbwtdcpu none +sbwtdio none`, and reload the owner's
user manager when it changes. A second converge SHALL change nothing.

#### Scenario: the converge turns busy-wait off for the user manager's units {#deployment/FR-2306/S1}
- **GIVEN** a repository row marked `prepush: true` that the owner works in
- **WHEN** the loop play converges, and then converges again
- **THEN** the owner's `62-lagrange-busy-wait.conf` holds that `ERL_AFLAGS` line and the second converge reports no change
