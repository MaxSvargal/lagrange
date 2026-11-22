## ADDED Requirements

### Requirement: `coding-loop/FR-729` - a loop prepush takes the seat that finishes first

The loop's prepush, the staging check of `Lagrange.Loop.Staging` and a
landing's prepush, SHALL be decided by `Gatehouse.HeavyRun.Route.decide/4`
for the kind `prepush` with the local report and each remote seat of the
repository, as the heavy queue's admission decides a run
(`testing/FR-1347`). When a remote seat wins, the prepush SHALL run there
through `mix gatehouse.remote prepush` and SHALL take no local heavy seat;
a refused remote run SHALL fall back to the local gate. Its verdict SHALL
be recorded on its tree either way, and its log SHALL start with the route
line. `GATEHOUSE_LOCAL_ONLY=1` SHALL keep it local.

#### Scenario: a staging prepush on a loaded loop host goes to the check host {#coding-loop/FR-729/S1}
- **GIVEN** a loop host whose heavy seats are held and queued over an hour, and a check host whose estimate for a prepush is 1200 s
- **WHEN** the loop stages a head
- **THEN** `mix gatehouse.remote prepush --seat check-178` runs, no local heavy seat is taken, and a green run records the head's tree as passed on `prepush`

#### Scenario: a refused remote prepush runs locally {#coding-loop/FR-729/S2}
- **GIVEN** the same seats and a check host that refuses the run
- **WHEN** the loop stages a head
- **THEN** the prepush runs on the loop host and its log names the refusal
