## ADDED Requirements

### Requirement: `coding-loop/FR-12292` - a unit has a variable only when its caller has a value of it

A transient unit the platform starts (a loop, an answer delivery, a queued heavy run) SHALL have a variable its caller passes on only when the caller holds a non-empty value of it; a name the caller does not hold, or holds empty, SHALL be left out of the `systemd-run` arguments. `Lagrange.Env` SHALL read an empty variable as unset.

#### Scenario: an unset or empty variable is absent in the unit {#coding-loop/FR-12292/S1}
- **GIVEN** a watch with no `LAGRANGE_PATH` and no `MIX_BUILD_ROOT`, or with both empty, and a user manager that sets a bare name its caller lacks to the empty text
- **WHEN** the watch starts a delivery's unit
- **THEN** the unit has neither variable, has no empty variable, and has the watch's `PATH`
