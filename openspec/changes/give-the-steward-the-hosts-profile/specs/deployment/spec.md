## ADDED Requirements

### Requirement: `deployment/FR-12275` - the steward reads the host profile of the loops it serves

The loop_host role SHALL name the host profile it writes for the loops' owner in the steward's environment as `LAGRANGE_LOOP_HOST`, so that a steward pass reads the same `lane_reports` as the loops. A `LAGRANGE_LOOP_HOST` in `lagrange_steward_env` SHALL take its place.

#### Scenario: the steward's environment names the owner's profile {#deployment/FR-12275/S1}
- **GIVEN** a loop host whose loops run as `dev1`
- **WHEN** the role writes the steward's environment
- **THEN** it holds `LAGRANGE_LOOP_HOST=/home/dev1/.config/lagrange/loop_host.exs`, and a value of `lagrange_steward_env` comes after it
