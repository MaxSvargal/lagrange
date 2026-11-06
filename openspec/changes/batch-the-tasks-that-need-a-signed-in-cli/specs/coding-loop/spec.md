## ADDED Requirements

### Requirement: `coding-loop/FR-148` - the loop reports the machine's readiness before work starts

`mix lagrange.loop doctor` SHALL run, without a change, each start check
that needs no change (the base ref, the tools on `PATH`, the coder's
environment, the loop's database) and the agent CLI's sign-in, SHALL
print one line per check naming the failure and the command that fixes
it, and SHALL exit non-zero when any check fails. A sign-in the agent
cannot report SHALL print as unknown and SHALL NOT fail. `mix
lagrange.loop run` SHALL refuse to start a change that holds an unticked
task needing the signed-in CLI while the CLI reports signed out, naming
those tasks.

#### Scenario: a signed-out CLI is reported up front {#coding-loop/FR-148/S1}
- **GIVEN** a fixture product whose agent reports signed out and whose other checks pass
- **WHEN** a person runs `mix lagrange.loop doctor`
- **THEN** it exits non-zero, the sign-in line says signed out and names the sign-in command, and every other line says ok

#### Scenario: unknown sign-in does not block {#coding-loop/FR-148/S2}
- **GIVEN** the fixture of S1 with an agent that cannot report sign-in
- **WHEN** a person runs `mix lagrange.loop doctor`
- **THEN** it exits 0 and the sign-in line says unknown

#### Scenario: run refuses a change that needs the CLI {#coding-loop/FR-148/S3}
- **GIVEN** the fixture of S1 and a change with an unticked task that runs `mix test.live`
- **WHEN** `mix lagrange.loop run` starts the change
- **THEN** it refuses before building a worktree, naming the task and the sign-in
