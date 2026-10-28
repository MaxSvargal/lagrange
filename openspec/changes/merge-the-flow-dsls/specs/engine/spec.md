## MODIFIED Requirements

### Requirement: `engine/FR-399` — a pipeline declares the artifact types its stages exchange

A pipeline SHALL declare every artifact type its stages consume or produce,
in the `artifacts` section of its flow declaration (`Lagrange.Engine.Flow`). A declaration
SHALL name the type and where its bytes live: `:inline` (a map in the
artifact row), `:object` (bytes in tenant storage), `{:record, Resource}`
(a row the product already keeps), or `:unrecorded` with a non-blank reason.
A recorded type SHALL name an `extract` hook of arity 2 taking the run and
the finished stage or decided gate. `preview` (arity 1) and `diff`
(arity 2) are optional. The engine SHALL NOT name a product's type: every
product type it handles is read from the run's pipeline. A type the engine
itself records, such as an executor recording, is declared by the engine in
its own declaration, as its own gate kinds are, and a pipeline declaring a
type of the same name SHALL fail to compile.

#### Scenario: a well-formed declaration compiles and is readable {#engine/FR-399/S1}
- **WHEN** a pipeline declares `artifact :plan, stored: :inline, extract: {M, :plan}` with `M.plan/2` defined
- **THEN** the pipeline compiles
- **AND** `Lagrange.Engine.Pipeline.Info.artifacts/1` returns the declaration with its storage and hooks

#### Scenario: an unrecorded type without a reason is refused {#engine/FR-399/S2}
- **WHEN** a pipeline declares `artifact :code, stored: :unrecorded` with no reason, or a blank one
- **THEN** compilation fails with a `Spark.Error.DslError` naming `code`

#### Scenario: a hook missing at its arity is refused {#engine/FR-399/S3}
- **WHEN** a type declares `extract: {M, :plan}` and `M` exports `plan/1` but not `plan/2`
- **THEN** compilation fails naming the type and `M.plan/2`

#### Scenario: a declaration through the old name compiles for one pin {#engine/FR-399/S4}
- **WHEN** a module uses `Lagrange.Engine.Pipeline.Dsl` and declares the same artifacts as through `Lagrange.Engine.Flow`
- **THEN** it compiles with one deprecation warning naming `Lagrange.Engine.Flow`
- **AND** `Lagrange.Engine.Pipeline.Info.artifacts/1` returns the same declarations for both
