## ADDED Requirements

### Requirement: `verification/FR-1583` - formatting a touched file on an agent host compiles nothing

On an agent host the format of a touched file SHALL take the formatter plugins and imported deps from a prebuilt build that matches the lock, or, when none matches, SHALL send the file to the check host and write the formatted text back. It SHALL start no compile. With neither source available it SHALL exit non-zero with a line naming the prebuilt build path it looked for and the check host it could not reach.

#### Scenario: a prebuilt build serves the plugins {#verification/FR-1583/S1}
- **GIVEN** an agent host, an umbrella with a path-dep plugin, and a prebuilt build that matches the lock
- **WHEN** a touched file is formatted
- **THEN** the file is formatted and no compile ran

#### Scenario: a stale build routes to the check host {#verification/FR-1583/S2}
- **GIVEN** the umbrella of S1 and a prebuilt build behind the lock
- **WHEN** a touched file is formatted
- **THEN** the check host formats it, the formatted text is written to that file only, and no compile ran on the agent host

#### Scenario: no source is a refusal {#verification/FR-1583/S3}
- **GIVEN** the umbrella of S1, no prebuilt build and an unreachable check host
- **WHEN** a touched file is formatted
- **THEN** the step exits non-zero with the line naming both, and no compile ran
