# axonn_engine_contract

What a product writes against to run on the Axonn engine: the pipeline DSL
(`Axonn.Engine.Pipeline.Dsl`, read through `Axonn.Engine.Pipeline.Info`),
the engine's own declaration, and the behaviours a product's seam modules
implement (`Lifecycle`, `Restorable`, `PromptSource`, `ProfileSource`,
`Observer`, `Check`, `Tool`, `Roles.Role`, `Invariant`).

It depends on `spark` alone and names no module it does not define
(`agents/FR-440`). The engine that runs a pipeline is `apps/axonn`.
