## 1. One entry point

- [x] 1.1 Move Lagrange's 18 caller files, the starter template among them, to `use Lagrange.Engine.Flow`. Verify: engine suite passes and `Pipeline.Info` output for each caller is unchanged; oracle: the info diff.
  - Decided 2026-10-29: the oracle dumped every arity-1 `Pipeline.Info` function for the ten compiled callers in `lib` and `test/support` before and after the move; the 420 values are equal (two-key `capacity` maps print their keys in another order, the maps are equal).
- [x] 1.2 `Pipeline.Dsl` becomes a shim over `Flow` that warns once at compile time naming `Lagrange.Engine.Flow`. Verify: test keyed `engine/FR-399/S4`; oracle: the warning text and the equal `Info` output.
  - Decided 2026-10-29: the shim is a plain `__using__` macro that warns through `IO.warn/2` at the caller and expands to `use Lagrange.Engine.Flow`, so the declared module is a `Flow` module.
  - Fault injection 2026-10-29: a warning that does not name `Lagrange.Engine.Flow` fails `dsl_alias_test.exs`.
- [x] 1.3 Update `usage-rules.md`, README and the generated DSL docs. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: the generated DSL docs under `documentation/dsls/` are per extension and name neither entry point, so they are unchanged.

## 2. Removal (next pin)

- Decided 2026-10-29: the removal (former task 2.1) moves to the change `remove-the-pipeline-dsl-alias`, so this change archives with the shim in place and the products' next pin bump compiles.
- Decided 2026-10-29: `engine/FR-399/S4` is titled "a declaration through the old name", without "for one pin", so `remove-the-pipeline-dsl-alias` can rewrite its body under the same title (`openspec validate` matches a MODIFIED block's scenarios by title).
