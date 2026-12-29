## 1. A new key's seed starts from the newest seed (`coding-loop/FR-446`)

- [x] 1.1 Write `coding-loop/FR-446/S4` first in `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs`; red on the base, which runs `mix deps.compile` in every package and compiles the dependency again in a lost scratch. Then seed the scratch from the newest whole seed, write `CONFIGS` and `_build/SEED`, take one build per scratch, run `mix deps.loadpaths` when the configuring files match, and record the `seed_build` event, in `packages/lagrange_loop/lib/lagrange/loop/warm.ex` by design D1 to D4. Teach the stub `mix` of `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs` `deps.loadpaths`. Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/warm_package_seed_cost_test.exs test/lagrange/loop/warm_package_seed_test.exs test/lagrange/loop/warm_seed_test.exs` green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex:648 -- `build_scratch/5` never seeds the scratch from the newest seed and always runs `mix deps.compile`, as the base does.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs:128 -- `coding-loop/FR-446/S4`, the package runs `deps.compile` and the dependency compiles again.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
