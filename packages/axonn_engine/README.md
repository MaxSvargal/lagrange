# axonn_engine

The Axonn engine, the framework's one package: the pipeline DSL
(`Axonn.Engine.Pipeline.Dsl`, read through `Axonn.Engine.Pipeline.Info`),
the engine's own declaration, the behaviours a product's seam modules
implement (`Lifecycle`, `Restorable`, `PromptSource`, `ProfileSource`,
`Observer`, `Check`, `Tool`, `Roles.Role`, `Invariant`), and the runtime that
admits and runs a pipeline (`engine/FR-450`).

It names no umbrella app. A host depends on it, configures it under
`config :axonn_engine, Axonn.Engine` and starts `Axonn.Engine.Supervisor`.
