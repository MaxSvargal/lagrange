## 1. One entry point

- [ ] 1.1 Move Lagrange's 18 caller files, the starter template among them, to `use Lagrange.Engine.Flow`. Verify: engine suite passes and `Pipeline.Info` output for each caller is unchanged; oracle: the info diff.
- [ ] 1.2 `Pipeline.Dsl` becomes a shim over `Flow` that warns once at compile time naming `Lagrange.Engine.Flow`. Verify: test keyed `engine/FR-399/S4`; oracle: the warning text and the equal `Info` output.
- [ ] 1.3 Update `usage-rules.md`, README and the generated DSL docs. Verify: `mix precommit` passes. {no-behavior: docs}

## 2. Removal (next pin)

- [ ] 2.1 After axonn moves, delete the shim and add `### Breaking`. Verify: `git grep "use Lagrange.Engine.Pipeline.Dsl" -- packages` names only the CHANGELOG (`Pipeline.Dsl.Extension` stays, so the bare name never greps empty); `mix gatehouse.api` passes.
