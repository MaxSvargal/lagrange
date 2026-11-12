## ADDED Requirements

### Requirement: `deployment/FR-352` - the host installs a `lagrange-loop` wrapper

The `loop_host` role SHALL install `lagrange-loop` on the host's `PATH`.
`lagrange-loop REPO ARGS...` SHALL source `~/.config/lagrange/loop.env` and
REPO's env file, set `PATH`, `MIX_ENV` and `LAGRANGE_LOOP_HOST`, change to
REPO's checkout and run `mix lagrange.loop ARGS...`. An unknown REPO SHALL
exit 1 listing the known ones.

#### Scenario: the wrapper sets the environment {#deployment/FR-352/S1}
- **GIVEN** a converged host with repository `lagrange`
- **WHEN** `lagrange-loop lagrange status` runs from any directory
- **THEN** it reports the loop's status without any exported variable

#### Scenario: an unknown repository is named {#deployment/FR-352/S2}
- **GIVEN** the same host
- **WHEN** `lagrange-loop nope status` runs
- **THEN** it exits 1 and lists `lagrange`
