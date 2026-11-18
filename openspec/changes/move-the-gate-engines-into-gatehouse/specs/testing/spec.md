## ADDED Requirements

### Requirement: `testing/FR-1193` — every project's gate runs under the framework's scheduler and guard

A project's gate SHALL run its static steps by their declared class: `alone` steps by themselves, `reads` steps side by side, and `writes` steps one at a time. A gate run SHALL fail, naming the step, when the Mix project or the working directory changed while a step that is not `alone` ran. A project SHALL get both without code of its own.

#### Scenario: two read-only steps of a product {#testing/FR-1193/S1}
- **GIVEN** a product gate with two steps of class `reads` and no gate module of its own
- **WHEN** precommit runs
- **THEN** the two steps run at the same time, and the run's report shows them overlapping

#### Scenario: a step that changes directory {#testing/FR-1193/S2}
- **GIVEN** a product step of class `reads` that changes the working directory
- **WHEN** precommit runs
- **THEN** the run fails naming that step and the directory it left behind

### Requirement: `testing/FR-1206` — a product declares only its own layers

The layer check SHALL read the framework packages' layers from the framework's own declaration in the project's dependency, and the product's layers from the product's declaration. A product's declaration SHALL NOT need a row for a framework package. A call into a lower layer that the framework declares reachable SHALL pass.

#### Scenario: a product calls a lower framework package {#testing/FR-1206/S1}
- **GIVEN** a product whose `ops/layers.exs` names only its own apps, and a product module calling a framework kernel module
- **WHEN** `mix gatehouse.layers check` runs
- **THEN** it passes, and its table lists the kernel's layer from the framework's declaration

#### Scenario: a call upward from the product {#testing/FR-1206/S2}
- **GIVEN** a product module of a lower declared layer calling a product module of a higher one
- **WHEN** `mix gatehouse.layers check` runs
- **THEN** it fails naming both modules and their layers

### Requirement: `testing/FR-1195` — reference layers class modules by declared roots

The reference-layer check SHALL class a module under a configured framework root at the framework's layer, and a module under the configured product root by the product's contexts declaration. A framework module missing from the product's contexts declaration SHALL be classed, not reported as unknown. The shipped check SHALL name no product.

#### Scenario: a framework module the product does not list {#testing/FR-1195/S1}
- **GIVEN** a product whose contexts declaration lists only its own contexts, and a product module that references a framework module
- **WHEN** `mix gatehouse.reference_layers` runs
- **THEN** the framework module is classed at the framework layer and the check passes

#### Scenario: a product context reached from below {#testing/FR-1195/S2}
- **GIVEN** a product context of a lower rank that references one of a higher rank
- **WHEN** `mix gatehouse.reference_layers` runs
- **THEN** it fails naming both contexts and their ranks

### Requirement: `testing/FR-1196` — a tier without declared inputs still runs

The lane table SHALL rerun a tier whose declared inputs changed. A tier that declares no inputs SHALL be keyed on the Elixir closure of its tests, and the gate SHALL warn naming the tier, rather than stop.

#### Scenario: a non-Elixir input changes {#testing/FR-1196/S1}
- **GIVEN** a product gate tier declaring `inputs: ["priv/fixtures/**"]` whose last run passed
- **WHEN** a fixture under that path changes and prepush runs
- **THEN** the tier's lane runs again

#### Scenario: a tier with no inputs {#testing/FR-1196/S2}
- **GIVEN** a product gate tier `{:gate, ["apps/my_app"]}` with no `inputs:`
- **WHEN** `mix gatehouse.lanes` prints the lane table
- **THEN** the tier has a lane, and the output warns naming the tier and the missing `inputs:`

### Requirement: `testing/FR-1197` — a product's tests answer the framework's pipeline gates

The gate-answers check SHALL count an answer in a product's tests to a gate of a pipeline the framework declares, reading the framework's pipeline index from the project's dependency.

#### Scenario: a product test answers a framework gate {#testing/FR-1197/S1}
- **GIVEN** a framework pipeline gate with no answer in the framework's tests, and a product test that answers it
- **WHEN** the product's gate-answers step runs
- **THEN** the gate is counted as answered, and the step passes

### Requirement: `testing/FR-1198` — serial lanes are partitioned by the machine's container memory

The lane table SHALL run a serial lane set in as many partitions as the container memory holds servers of the configured size, never more than the configured bound and at least one. When the container engine does not answer, it SHALL use the bound.

#### Scenario: memory for two servers {#testing/FR-1198/S1}
- **GIVEN** a serial lane set with a bound of four, a server size of 3 GiB and 7 GiB of container memory
- **WHEN** the lane table is built
- **THEN** it holds two partitions of that set, each with its own database

#### Scenario: no container engine {#testing/FR-1198/S2}
- **GIVEN** the same lane set and a container engine that does not answer within its timeout
- **WHEN** the lane table is built
- **THEN** it holds four partitions
