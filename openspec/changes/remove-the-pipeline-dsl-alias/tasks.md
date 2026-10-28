## 1. Removal

- [ ] 1.1 After axonn moves, delete the shim and add `### Breaking`. Verify: `git grep "use Lagrange.Engine.Pipeline.Dsl" -- packages` names only the CHANGELOG (`Pipeline.Dsl.Extension` stays, so the bare name never greps empty); `mix gatehouse.api` passes.
