## 1. Merge a moved main

- [x] 1.1 Write `coding-loop/FR-251/S1`..`S4` in `ops/test/land_test.exs` and see them fail, then merge `origin/main` before the gates and after them in `Ops.Land` for at most two rounds. Verify: `(cd ops && MIX_ENV=test mix test test/land_test.exs)` passes.

## 2. Docs and gates

- [x] 2.1 Update the `mix lagrange.land` text in `docs/agents/gates.md` and the task moduledoc. Verify: `mix openspec.check` passes (doc references). {no-behavior: docs text; no logic}
- [x] 2.2 Run both gates. Verify `mix precommit` and `mix openspec.check` each exit 0. {no-behavior: gate runs; no logic}
