## ADDED Requirements

### Requirement: `deployment/FR-2237` - the loop host's mix route converges alone under `loop_mix`

The loop_host role SHALL tag `loop_mix` every task that installs the
loop host's `lagrange-mix`, `lagrange-mix-seat`, the mix settings
(`/etc/lagrange/mix.env` and the check-host key), their PATH entries,
each loop account's `lane-run.env`, the fallback slot directory, and the
health pass's collectors, service and timer. `mix host.converge HOST
--tags loop_mix` SHALL run those tasks and the `always` tasks of every
role, and no other task.

#### Scenario: the loop play under the loop_mix tag lists the mix route and nothing else {#deployment/FR-2237/S1}
- **GIVEN** the loop_host fixture's derived playbook
- **WHEN** the play is listed with `--list-tasks --tags loop_mix`
- **THEN** it lists `loop_host : The mix of a loop host that builds nothing`, `loop_host : Its settings, the first check host and the check-host key`, `loop_host : The focused-run client's settings in each loop account's home` and `loop_host : The health pass's service and timer`, does not list `loop_host : The entry that runs a lane's commit gate on a bundled tree`, and every other role's listed task is tagged `always`

#### Scenario: a loop_mix converge passes the tag to the play {#deployment/FR-2237/S2}
- **GIVEN** a stand-in runner
- **WHEN** `mix host.converge --dry-run --tags loop_mix` runs
- **THEN** the runner gets `--tags loop_mix` and the plan notes the roles the tag selects
