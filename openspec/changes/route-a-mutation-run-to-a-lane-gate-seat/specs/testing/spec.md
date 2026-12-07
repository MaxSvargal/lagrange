## ADDED Requirements

### Requirement: `testing/FR-2059` - a mutation run goes to a lane-gate seat like any heavy gate

`Gatehouse.HeavyRun.Remote.gate/1` SHALL map the kind `mix gatehouse.mutate` to a mix gate of `lagrange-lane-gate`
whose SPEC holds the ticket's command with every argument it was enqueued with, so the admitter of `testing/FR-1347`
may route a mutation ticket to a remote seat on a bundle of its tree. `lagrange-lane-gate REPO mix:SPEC` SHALL admit a
mix gate whose command is `gatehouse.mutate` as a heavy run, on a heavy seat, under the cost admission, the class and
the `--fallback` refusals a `step:NAME` run gets, and SHALL return its output, its exit and the files it changed as it
does for every mix gate. A `mix:` gate whose SPEC is not base64 SHALL still be refused with exit 2, and the refusal
SHALL name the form `mix:SPEC` expects; for `mix:gatehouse.mutate` it SHALL also name `mix gatehouse.mutate` as the
way to send a mutation run. A repository with no remote seat SHALL run the ticket locally as before.

#### Scenario: a mutation ticket is routed with its arguments {#testing/FR-2059/S1}
- **GIVEN** a repository whose `.gatehouse.exs` names one remote seat that answers free and a local seat that is held
- **WHEN** `mix gatehouse.mutate --function M.f/1` is enqueued
- **THEN** the ticket is routed to the remote seat and the SPEC it sends decodes to `gatehouse.mutate --function M.f/1`

#### Scenario: the lane gate gives it a heavy seat {#testing/FR-2059/S2}
- **GIVEN** a fixture lane gate with one light seat free and its one heavy seat held
- **WHEN** a mix gate for `gatehouse.mutate` arrives
- **THEN** it waits for the heavy seat, not the light one, and runs once the heavy seat frees

#### Scenario: a plain name is refused with the form to use {#testing/FR-2059/S3}
- **GIVEN** the lane gate
- **WHEN** it is asked for `mix:gatehouse.mutate`
- **THEN** it exits 2 and its message names the base64 `mix:SPEC` form and `mix gatehouse.mutate`

#### Scenario: no remote seat keeps the local run {#testing/FR-2059/S4}
- **GIVEN** a repository with no remote seat
- **WHEN** `mix gatehouse.mutate` is enqueued
- **THEN** it runs on the local seat, as before
