## ADDED Requirements

### Requirement: `platform/FR-337` - a test run reads no setting from a .env file

In the `:test` config environment the framework's development env file SHALL
set no environment variable from a `.env` file, the project's or the main
checkout's. A variable set in the shell that runs the suite SHALL be kept.
The kernel SHALL expose the file reading as one function, which the
development env file calls outside `:test` and `:prod`, and which a task
that runs real service calls may call before its suite starts so that it
sees the developer's `.env`.

#### Scenario: a test run does not see the developer's .env {#platform/FR-337/S1}
- **GIVEN** a project whose `.env` sets `LAGRANGE_SANDBOX_MECHANISMS=beam` and a shell that does not set it
- **WHEN** its config is read in `:test`
- **THEN** `LAGRANGE_SANDBOX_MECHANISMS` is unset

#### Scenario: a live run loads the file itself {#platform/FR-337/S2}
- **GIVEN** the same project
- **WHEN** a task calls the kernel's loader before its suite starts
- **THEN** `LAGRANGE_SANDBOX_MECHANISMS` is `beam`, and a variable the shell already set keeps its value
