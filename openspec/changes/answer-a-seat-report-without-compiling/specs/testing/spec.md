## ADDED Requirements

### Requirement: `testing/FR-1516` - a routing tie goes to the remote seat

When two seats' expected finish times are equal, `Gatehouse.HeavyRun.Route.decide/4` SHALL choose a remote seat over the local seat, and between remote seats the one with the most free cores. With no known duration for the kind on any seat the local seat SHALL still be chosen. The reason is the operator's rule of 2026-11-22: the checks agents run in loops run on the CI host next to the sandboxes.

#### Scenario: equal finish times go remote {#testing/FR-1516/S1}
- **GIVEN** a local and a remote seat that both finish a prepush in 1000 s, neither over its ceiling
- **WHEN** `Route.decide/4` runs
- **THEN** it returns the remote seat, and its line ends `-> dev1`

#### Scenario: no known duration stays local {#testing/FR-1516/S2}
- **GIVEN** a local and a remote seat with no duration for the kind
- **WHEN** `Route.decide/4` runs
- **THEN** it returns the local seat
