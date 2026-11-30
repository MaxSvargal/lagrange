## ADDED Requirements

### Requirement: `verification/FR-1577` - the scoped-tests handler runs no test on an agent host or over the load ceiling

The `PostToolUse` handler of `verification/FR-1332` that runs a test file after an edit SHALL NOT run `mix test` on a host the settings mark as an agent host, nor on a host whose one-minute load over its CPUs is above the settings' ceiling. It SHALL answer with one line naming the rule and the host, and, when the setting `hooks.route_tests` is true, SHALL run the file on the check host through the lane gate entry instead.

#### Scenario: an agent host skips {#verification/FR-1577/S1}
- **GIVEN** a host marked as an agent host and an edit of a `*_test.exs`
- **WHEN** the handler runs
- **THEN** no `mix` process starts and the answer names the rule

#### Scenario: a loaded host skips {#verification/FR-1577/S2}
- **GIVEN** a host not marked as an agent host whose load is above the ceiling
- **WHEN** the handler runs
- **THEN** no `mix` process starts and the answer names the load and the ceiling

#### Scenario: a quiet developer host runs {#verification/FR-1577/S3}
- **GIVEN** a host that is neither marked nor loaded
- **WHEN** the handler runs
- **THEN** it runs `mix test FILE` as before
