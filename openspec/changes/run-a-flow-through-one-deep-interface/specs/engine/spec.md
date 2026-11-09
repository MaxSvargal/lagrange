## ADDED Requirements

### Requirement: `engine/FR-574` - one public entry starts, signals and reads a process run

`Lagrange.Engine.Flow` SHALL be the only public module through which a
product starts a process run, signals it, reads its status and lists the
runs of a subject. The
engine SHALL publish no second function that signals a run. The
upgrader SHALL rewrite a product call to a removed entry into the
`Lagrange.Engine.Flow` call and name each call site. A refused run
start or gate answer SHALL be a `Lagrange.Engine.Port.AgentRuns.Refused`
whose `detail` is the engine's reason and whose message reads as before,
`the run could not start: ` and the reason, and the upgrader SHALL rewrite a
product match on the reason of `Lagrange.Engine.Run.Request.Refused` into
a match on that `detail`.

#### Scenario: start, park and signal through the entry {#engine/FR-574/S1}
- **GIVEN** a flow whose second step waits on the signal `:approved`
- **WHEN** a test calls `Lagrange.Engine.Flow.start/3`, then `Lagrange.Engine.Flow.signal/4` with `:approved`, and drains the queue
- **THEN** `Lagrange.Engine.Flow.status/2` answers `:done` for that run

#### Scenario: no second signal entry {#engine/FR-574/S2}
- **GIVEN** the engine's `api.snapshot` after the change
- **WHEN** it is searched for public functions named `signal`
- **THEN** it holds `Lagrange.Engine.Flow.signal/4` and `Lagrange.Engine.Port.AgentRuns.signal/4` and no other

#### Scenario: an old call rewritten {#engine/FR-574/S3}
- **GIVEN** a fixture product module calling `Lagrange.Engine.signal(run_id, :approved, %{}, [])`
- **WHEN** `mix lagrange.upgrade` runs on it
- **THEN** the call reads `Lagrange.Engine.Flow.signal(run_id, :approved, %{}, [])`, the notice names its file and line, and the fixture compiles

#### Scenario: a refusal keeps the engine's reason {#engine/FR-574/S4}
- **GIVEN** a deleted thread and a decided gate
- **WHEN** a test requests a run on the thread through `Run.:request` and answers the gate through `Gate.:answer`
- **THEN** each error holds a `Lagrange.Engine.Port.AgentRuns.Refused`, with `detail` `{:thread_not_open, thread_id, :deleted}` and `{:gate_not_open, gate_id, :decided}`, each message reads `the run could not start: ` and that reason after its bread crumbs, and the thread has no run

#### Scenario: a refusal match rewritten {#engine/FR-574/S5}
- **GIVEN** a fixture product module matching `%Lagrange.Engine.Run.Request.Refused{reason: reason}` through an alias, and a `defimpl` for that module matching `%{reason: reason}`
- **WHEN** `mix lagrange.upgrade` runs on it
- **THEN** both read `detail: reason` on `Lagrange.Engine.Port.AgentRuns.Refused`, the alias is gone, and a notice names each site by file and line

### Requirement: `engine/FR-575` - the engine domains publish reads, not every action

The engine's resources SHALL be grouped into four domains: threads,
runs, decisions and tuning, none named after an existing engine module. A code interface that no declared product reads SHALL be
internal and SHALL name the public function to use instead. A product
reference to an internal engine function SHALL fail the product's
surface check, naming the facade.

#### Scenario: a product calls an internal action {#engine/FR-575/S1}
- **GIVEN** a fixture product that calls an internal engine code interface which names `Lagrange.Engine.Flow.start/3` as its facade
- **WHEN** the product's surface check runs
- **THEN** it fails, naming the call and `Lagrange.Engine.Flow.start/3`

#### Scenario: a read products use stays public {#engine/FR-575/S2}
- **GIVEN** a fixture product that reads a run with the runs domain's public read
- **WHEN** the product's surface check runs
- **THEN** it reports nothing for that call

### Requirement: `engine/FR-576` - a flow step runs a Reactor

A flow step SHALL be able to name a Reactor module. The step SHALL run
the reactor with the flow state as its inputs, SHALL take the reactor's
result as the step's result, and on a failing reactor SHALL let the
reactor compensate and undo its own steps before the flow step fails.
The flow's waits and signals SHALL work around such a step as around
any other.

#### Scenario: a reactor that succeeds {#engine/FR-576/S1}
- **GIVEN** a flow whose first step names a two-step reactor that returns `%{total: Decimal.new("10")}` and whose second step waits on `:approved`
- **WHEN** the flow starts, is signalled `:approved` and the queue drains
- **THEN** the run ends `:done` and its state holds `total` equal to `Decimal.new("10")`

#### Scenario: a reactor that fails half way {#engine/FR-576/S2}
- **GIVEN** a flow step naming a reactor whose first step writes a row and whose second step returns an error
- **WHEN** the flow runs
- **THEN** the reactor's undo removes the row, the flow step fails with the reactor's error, and the flow's own compensation runs as for any failed step
