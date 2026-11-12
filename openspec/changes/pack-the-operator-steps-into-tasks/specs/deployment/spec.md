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

### Requirement: `deployment/FR-355` - the mirror's forward log is shown by a task

`mix host.forward_log` SHALL show the post-receive forward log of the
mirror: each push, the target, the result and the time, newest first, and
read only. A mirror without a forward row SHALL print "forward_log: nothing
to show" and exit 0.

#### Scenario: a failed forward is visible {#deployment/FR-355/S1}
- **GIVEN** a push whose forward failed
- **WHEN** `host.forward_log` runs
- **THEN** the push, the target and the failure are listed
