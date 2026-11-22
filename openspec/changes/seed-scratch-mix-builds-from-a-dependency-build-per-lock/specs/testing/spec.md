## ADDED Requirements

### Requirement: `testing/FR-1491` - a scratch Mix build in a test starts from compiled hex dependencies

A test support helper that compiles a scratch Mix project against the checkout's `deps` SHALL first place compiled builds of the hex dependencies for the same `mix.lock`, Elixir version, OTP release and `MIX_ENV` in the scratch build path. For `test` the source SHALL be the checkout's own dependency builds; for any other environment it SHALL be a dependency build kept once per key under the git common directory, filled by the first build that misses it. Path dependencies and the scratch app SHALL still compile into the scratch build path.

#### Scenario: a test build compiles no hex dependency {#testing/FR-1491/S1}
- **GIVEN** a checkout whose `_build/test/lib` holds every hex dependency of `lagrange_resource`
- **WHEN** a test calls `ScratchProduct.build(tmp, "test")`
- **THEN** the build output names `lagrange_resource` and `scratch_product` and no hex dependency, and the returned ebin holds the kit modules

#### Scenario: a prod build fills its key once {#testing/FR-1491/S2}
- **GIVEN** no dependency build for the `prod` key yet
- **WHEN** two tests call `ScratchProduct.build(tmp, "prod")` one after the other
- **THEN** the first compiles the hex dependencies once into the keyed directory and the second compiles none of them

### Requirement: `testing/FR-1492` - a cold scratch build is asked for by name

A scratch build SHALL be left empty of seeded dependencies only when its caller passes `cold:` with a reason.

#### Scenario: a cold build seeds nothing {#testing/FR-1492/S1}
- **GIVEN** the checkout of `testing/FR-1491/S1`
- **WHEN** a test calls `ScratchProduct.build(tmp, "test", cold: "measures a cold compile")`
- **THEN** the build output names the hex dependencies it compiled, as today
