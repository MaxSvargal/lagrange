# lagrange_engine

The Lagrange engine, the framework's one package: the pipeline DSL
(`Lagrange.Engine.Pipeline.Dsl`, read through `Lagrange.Engine.Pipeline.Info`),
the engine's own declaration, the behaviours a product's seam modules
implement (`Lifecycle`, `Restorable`, `PromptSource`, `ProfileSource`,
`Observer`, `Check`, `Tool`, `Roles.Role`, `Invariant`), and the runtime that
admits and runs a pipeline (`engine/FR-450`).

It names no umbrella app. A host depends on it, configures it under
`config :lagrange_engine, Lagrange.Engine` and starts `Lagrange.Engine.Supervisor`.
