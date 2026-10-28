## 1. One entry point

- [ ] 1.1 Move Lagrange's 18 callers to `use Lagrange.Engine.Flow`. Verify: engine suite passes and `Pipeline.Info` output for each caller is unchanged; oracle: the info diff.
- [ ] 1.2 `Pipeline.Dsl` becomes a shim over `Flow` that warns once at compile time naming `Lagrange.Engine.Flow`. Verify: a fixture module using it compiles with the warning.
- [ ] 1.3 Update `usage-rules.md`, README and the generated DSL docs. Verify: `mix precommit` passes. {no-behavior: docs}

## 2. Removal (next pin)

- [ ] 2.1 After axonn and Reelsberry move, delete the shim and add `### Breaking`. Verify: `git grep Pipeline.Dsl -- packages` names only the CHANGELOG; `mix gatehouse.api` passes.
