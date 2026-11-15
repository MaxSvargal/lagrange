## ADDED Requirements

### Requirement: `coding-loop/FR-473` - a rehearsal runs on the loop host and returns its record

`mix lagrange.loop rehearse CHANGE --on HOST` SHALL push the lane branch to
HOST, run the rehearsal there through the `loop_host` role file
`lagrange-rehearse` with the loop's signed-in CLI, and bring `rehearsal.txt`
back as one commit on the lane. It SHALL push no ref other than the lane
branch, and SHALL exit with the rehearsal's status.

#### Scenario: a lane rehearsed on the host {#coding-loop/FR-473/S1}
- **GIVEN** a lane with a change that has no `rehearsal.txt`, and a host whose CLI is signed in
- **WHEN** the command runs with `--on HOST`
- **THEN** the lane gains one commit holding `rehearsal.txt` and the host holds no ref changed beyond the lane

#### Scenario: main stays put {#coding-loop/FR-473/S2}
- **GIVEN** a rehearsal on the host
- **WHEN** it ends, converged or not
- **THEN** the host mirror's main is unchanged

### Requirement: `coding-loop/FR-474` - a local rehearsal checks its preconditions first

Before it makes a worktree or a scratch repository, a local `mix
lagrange.loop rehearse` SHALL check that the agent CLI is signed in and
that the rehearsal database has the schema the loop needs, within one
second. On failure it SHALL exit non-zero naming the cause and `--on HOST`
as the way out, and SHALL start nothing.

#### Scenario: signed out {#coding-loop/FR-474/S1}
- **GIVEN** a CLI that reports it is not signed in
- **WHEN** a local rehearsal starts
- **THEN** it exits non-zero within one second naming the sign-in and `--on HOST`, with no scratch repository made

#### Scenario: unmigrated database {#coding-loop/FR-474/S2}
- **GIVEN** a signed-in CLI and a rehearsal database missing a column of `items`
- **WHEN** a local rehearsal starts
- **THEN** it exits non-zero naming the missing column and `--on HOST`, with no scratch repository made
