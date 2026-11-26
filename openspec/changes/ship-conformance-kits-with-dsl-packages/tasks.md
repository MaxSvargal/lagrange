## 1. Transitions kit

- [x] 1.1 After `take-test-code-out-of-lib`, move `Lagrange.Resource.Test.Transitions` from `test/support` into `lagrange_resource`'s `test_kit/`, keeping its module name and `use`; verify `testing/FR-1012/S1`; oracle: leaving the module in `test/support` fails S1's product build, and putting it in `lib` puts it in S1's release.
  Verified 2026-11-25 on lane/kitfin-1125: `packages/lagrange_resource/test/lagrange/resource/transitions_kit_test.exs` (`testing/FR-1012/S1`) passes: the kit compiles from `test_kit/`, which `package.files` ships, and derives a race per guard. The product half of S1 is `ops/test/test_kit_reaches_the_test_build_test.exs` and `ops/test/test_kit_build_test.exs`, whose `ScratchProduct.kit/0` now lists the kit; those two compile a product and were not run here (load 200 to 300 on 130). The module is tagged `tier: :public`.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/transitions.ex -- the module left in test/support/lagrange/resource/test/
  Caught-by: packages/lagrange_resource/test/lagrange/resource/transitions_kit_test.exs:39 -- "the kit is compiled from test_kit/, which the package ships, and derives a race per guard"

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate ship-conformance-kits-with-dsl-packages --strict`.
  Gate: `lagrange-lane-gate lagrange precommit` green on 178 at tree f65020c8699e (lane/kitfin-1125 f776e9969), base main 61469e52a, 2026-11-25; `openspec validate --strict` exit 0.
