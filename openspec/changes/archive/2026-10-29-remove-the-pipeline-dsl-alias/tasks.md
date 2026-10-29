## 1. Removal

- [x] 1.1 After axonn moves, delete the shim and add `### Breaking`. Verify: `git grep "use Lagrange.Engine.Pipeline.Dsl" -- packages` names only the CHANGELOG (`Pipeline.Dsl.Extension` stays, so the bare name never greps empty); `mix gatehouse.api` passes.
  - Decided 2026-10-29: the grep also names `dsl_alias_test.exs`, the test keyed `engine/FR-399/S4`, which compiles the old name to prove it now fails naming the missing module. Neither product references `Lagrange.Engine.Pipeline.Dsl` (`git grep` in axonn and Reelsberry); axonn `main` still declares through its in-tree `Axonn.Engine.Pipeline.Dsl`, which is not this module.
