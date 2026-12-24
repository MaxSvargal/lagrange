## 1. Seed every env

- [ ] 1.1 Write `coding-loop/FR-1902/S1` first in `packages/lagrange_loop/test/lagrange/loop/slot_test.exs` and `coding-loop/FR-1902/S2` in `packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs`; both are red on the base, which seeds `test` only and the top-level `deps/` names only. Then seed `test` and `dev` and the in-tree packages of a dependency in `Lagrange.Loop.Warm.fill/4`, `seed_slot/4` and the seed build. Fault-injection plan: seed only `test` (caught by S1, the `dev` compile, and S2); name only top-level `deps/` (caught by S1 and S2); copy every app of `_build` (caught by S2, the product's app). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/slot_test.exs test/lagrange/loop/warm_seed_test.exs test/lagrange/loop/warm_package_seed_test.exs` green on 178.

## 2. Relocate and nice

- [ ] 2.1 Write `coding-loop/FR-1903/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs`; red on the base, which copies manifests as they are and runs mix at normal priority. Then relocate the copied apps' `.mix/compile.*` terms in `seed_slot/4` and wrap the seed build's runner in `nice -n 19`. Fault-injection plan: skip the relocation (caught by S1); match roots by prefix without a `/` (caught by S1, the `-other` path); run the build without `nice` (caught by S2). {tokens: 30000} {tier: standard}
  Verify: the same tests green on 178.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate seed-every-env-a-slot-compiles --strict`, and the 178 `step:affected` gate. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
