## ADDED Requirements

### Requirement: `deployment/FR-431` - the loop host checks dependency drift on main each night

The loop_host play SHALL install for the prepush account a `systemd --user`
`lagrange-deps-drift.timer`, enabled, on `lagrange_loop_deps_drift_schedule`
(default `*-*-* 02:00:00`, `Persistent=true`), whose oneshot service runs
`mix lagrange.loop deps_drift` (`coding-loop/FR-804`) once per repository
marked prepush, in a seat's clone at the mirror's `main` tip. A second
converge SHALL change nothing.

#### Scenario: the converge installs the timer {#deployment/FR-431/S1}
- **GIVEN** a loop host with one repository marked prepush
- **WHEN** the loop_host play converges
- **THEN** the account holds `lagrange-deps-drift.timer` and its service, the timer is enabled on the default schedule, and a second converge changes nothing

#### Scenario: the service checks each prepush repository {#deployment/FR-431/S2}
- **GIVEN** two repositories marked prepush
- **WHEN** the service runs
- **THEN** it runs `mix lagrange.loop deps_drift` once in a seat's clone of each, at its mirror's `main` tip
