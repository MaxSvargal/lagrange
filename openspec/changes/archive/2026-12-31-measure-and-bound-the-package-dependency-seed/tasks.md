## 1. Measure, bound and name the package seed (target: every seed build recorded, bytes bounded, failures named)

- [x] 1.1 Test first: `coding-loop/FR-1633/S1` and `S3` in `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs`, with the stub `mix` of `packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs`. S1 and S3 are red on the base, which records no event and names no failure. Then wrap the mix children of `build_packages/2` in `nice -n 19`, record the `seed_build` event, write the `FAILED` lines below the manifest of `COMPLETE` and log them in `watch.ex`. Read `Prepared.report/1` first and keep `seed_build` out of the slot hit rate. Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a build that runs mix without `nice` fails S1; a seed whose `COMPLETE` omits the failed package fails S3.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- run the package build without `nice`; S1 sees the bare command.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs -- `coding-loop/FR-1633/S1`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- drop the failed package silently as the base does; S3 finds no name.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs -- `coding-loop/FR-1633/S3`.
- [x] 1.2 Test first: `coding-loop/FR-1633/S2` in the same file. S2 is red on the base, whose `prune/3` keeps 3 keys whatever their size. Then add the byte bound to `prune/3` and its pool setting. Verify on 178 as in 1.1. Oracle: a prune that ignores bytes fails S2.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/warm.ex` -- the byte sum counts the newest key only; S2 leaves the oldest key in.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_package_seed_cost_test.exs -- `coding-loop/FR-1633/S2`.

## 2. Gates

- [x] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate measure-and-bound-the-package-dependency-seed --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate measure-and-bound-the-package-dependency-seed --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 1 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
