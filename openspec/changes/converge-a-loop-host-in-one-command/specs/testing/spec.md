## ADDED Requirements

### Requirement: `testing/FR-1106` - a gate names a missing tool before its first step

A gate step MAY declare `tools:`, the executables its command runs.
Before its first step starts, a gate SHALL look up on `PATH` every tool
of every step due in this run, and when one is missing SHALL end the
run with the `environment` status of `testing/FR-1059`, kind `tool`,
naming each missing tool and the steps that need it, with the fix
`mise install` when the repository's `mise.toml` pins the tool and the
step's own fix otherwise, SHALL exit 75, and SHALL start no step. A step
skipped by its diff scope SHALL need none of its tools. A step whose
output holds `:enoent` or `command not found` together with an
executable that is not on `PATH` SHALL end `environment` with kind
`tool` naming it, declared or not.

#### Scenario: no uvx on PATH stops the gate in seconds {#testing/FR-1106/S1}
- **GIVEN** a `PATH` without `uvx`, a `mise.toml` pinning `uv`, and a prepush whose due `ansible_lint` step declares `tools: ["uvx"]`
- **WHEN** the gate runs
- **THEN** within 5 s it prints `environment:` with kind `tool`, `uvx`, `ansible_lint` and `mise install`, exits 75, and no step has started

#### Scenario: a skipped step needs none of its tools {#testing/FR-1106/S2}
- **GIVEN** a `PATH` without `uvx` and a precommit whose diff touches no path `ansible_lint` reads
- **WHEN** the gate runs
- **THEN** `ansible_lint` is skipped, the tool check passes, and the due steps run

#### Scenario: an undeclared tool found missing after the step {#testing/FR-1106/S3}
- **GIVEN** a step with no `tools:` whose command fails printing `** (ErlangError) Erlang error: :enoent` from a call to `uvx`, and no `uvx` on `PATH`
- **WHEN** the step ends
- **THEN** it reads `ENVIRONMENT` with kind `tool` naming `uvx`, not `failed`

#### Scenario: every tool present {#testing/FR-1106/S4}
- **GIVEN** a `PATH` holding every tool the due steps declare
- **WHEN** the gate runs
- **THEN** the first step starts and the run's table shows no `environment` row
