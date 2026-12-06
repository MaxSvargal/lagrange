## ADDED Requirements

### Requirement: `coding-loop/FR-2060` - a steward over a database no loop runs against decides nothing and alerts

Before it decides for a repository, a steward pass SHALL read the repository's last watch tick on its host. When no watch of that repository ticked on the host within three watch periods, or the tick cannot be read, the pass SHALL make no decision for the repository and SHALL open one alert item keyed `alert:steward:no_loop:REPO` addressed to the orchestrator; the first pass that reads a tick within three periods SHALL close it as resolved.

#### Scenario: a stale database gets one alert and no decision {#coding-loop/FR-2060/S1}
- **GIVEN** a policy that answers `base_conflict` asks, an open `base_conflict` ask of repository `alpha`, and `alpha`'s last watch tick four periods old
- **WHEN** two steward passes run
- **THEN** no answer is recorded, and exactly one open alert item `alert:steward:no_loop:alpha` exists

#### Scenario: a fresh tick closes the alert and the pass acts {#coding-loop/FR-2060/S2}
- **GIVEN** the open alert of S1
- **WHEN** a watch of `alpha` ticks and a steward pass runs
- **THEN** the alert item is closed with a `resolved` event and the ask is answered
