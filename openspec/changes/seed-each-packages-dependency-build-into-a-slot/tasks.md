## 1. Package builds in the seed and the slot

- [ ] 1.1 Write `coding-loop/FR-1600/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs` with a mix stand-in that builds a package's `dep_a` only when absent and tells the test; S1 is red on the base, whose `seed_slot/4` leaves `packages/pkg/_build` empty, so the package compile builds `dep_a`. Then keep the package builds and `KEY` in `Warm.fill/4` and copy them in `seed_slot/4` (design D2, D3). Oracle: a seed that ignores `KEY` seeds the reconfigured package of S2. {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- copy the package builds whatever the slot's package key; S2 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- copy the package builds without repairing their links; S1 fails on the link check.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/warm_package_seed_test.exs` green on the 178 lane gate.
- [ ] 1.2 After 1.1, write `coding-loop/FR-1600/S3` first in the same file over a fixture repository and a watch tick, as `warm_seed_test.exs` does; S3 is red on the base, whose seed builder runs no package command. Then run `mix deps.compile` per package in `from_commit/5` and keep nested `_build/` in the scratch's clean (design D1, D4). Oracle: a builder that stops at the first failing package leaves the later package out of S3's seed. {after: 1.1} {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- run no `deps.compile` in the packages; S3 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- give up the seed when one package fails; S3 fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/warm_package_seed_test.exs test/lagrange/loop/warm_seed_test.exs test/lagrange/loop/slot_test.exs` green on the 178 lane gate.

## 2. Figures and gates

- [ ] 2.1 After 1.2, record under this task the dependency apps a package's compile builds in a seeded slot before and after, from the S1 test, and one real figure from a slot if one can be taken without starting a loop. Verify: the figures and their source are written here. {after: 1.2} {no-behavior: a measurement} {tokens: 5000} {tier: standard}
- [ ] 2.2 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate seed-each-packages-dependency-build-into-a-slot --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
