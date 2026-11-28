## ADDED Requirements

### Requirement: `deployment/FR-1618` - the host profile renders a row's route floor

The loop host role SHALL write a row's `route_floor` into the account's `host_profile.exs` when the row holds a number of 0 or more, and SHALL write no `route_floor` key when the row has none.

#### Scenario: a row with a route floor renders it, a row without renders none {#deployment/FR-1618/S1}
- **GIVEN** two account rows, one with `route_floor: 3` and one without the key
- **WHEN** the host profile template is rendered for each
- **THEN** the first profile holds `route_floor: 3` and the second holds no `route_floor` key
