## 1. Fetch deps after a merge

- [ ] 1.1 Write `coding-loop/FR-255/S1`..`S5` in `ops/test/land_test.exs` and see them fail, then run `mix deps.get` in `Ops.Land` after each merge that changed a `mix.lock`. Verify: `(cd ops && MIX_ENV=test mix test test/land_test.exs)` passes. Fault-injection: run `mix deps.get` after every merge; S4 fails. Caught-by: `coding-loop/FR-255/S4`.

## 2. Docs and gates

- [ ] 2.1 Update the `mix lagrange.land` text in `docs/agents/gates.md` and the moduledoc. Verify: `mix openspec.check` passes. {no-behavior: docs text; no logic}
- [ ] 2.2 Run both gates. Verify `mix precommit` and `mix openspec.check` each exit 0. {no-behavior: gate runs; no logic}
