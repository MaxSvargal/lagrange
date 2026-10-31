## 1. The moves a contraction names

- [x] 1.1 Tag `platform_migrations_moving_test.exs` with `deployment/FR-089/S1` and `S2` and point its moduledoc at the requirements. {no-behavior: test metadata} Verify: the file passes; `mix openspec.check`.
- [x] 1.2 `migrate_moving/3` runs each pending contraction's `@moves` before it; `Release.migrate/0` loses its argument; `api.snapshot` and `surface.baseline` follow. Verify: FR-090 S1, S2 and S4 in the same file, on probe modules that record the columns they see.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migrations.ex -- `before_contractions/3` folds every named move into the first contraction
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_migrations_moving_test.exs -- "each contraction's move runs at its own place"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migrations.ex -- `run_moves/2` skips `callable/2`
  Caught-by: packages/lagrange_kernel/test/lagrange/platform_migrations_moving_test.exs -- "a named move missing from the release stops setup before the contraction"
- [x] 1.3 `DropOldEngineColumns` declares `@moves [Lagrange.Engine.RunFactsMove]`. {no-behavior: an attribute; 1.2 reads it, and axonn's `release_setup_test.exs` runs it after the re-pin}
- [x] 1.4 `docs/agents/conventions.md`, the migrations paragraph. {no-behavior: documentation}
