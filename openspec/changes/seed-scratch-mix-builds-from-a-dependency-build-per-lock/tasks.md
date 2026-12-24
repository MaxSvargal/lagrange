## 1. Seeded scratch builds (target: each of the two tests under 300 s)

- [ ] 1.1 Write `testing/FR-1527/S1` and `S2` first in `ops/test/scratch_product_seed_test.exs`, counting the `==>` dependency headers in the build output. S1 is red on the base, which compiles every hex dependency. Then seed the build path as design D1 says. Verify S1 and S2, and re-measure the two `test_kit_*` tests on an idle host. Oracle: a build that prints a `==> ash` header fails S1. {tokens: 30000} {tier: standard}

## 2. Cold builds on request

- [ ] 2.1 Write `testing/FR-1528/S1` first in the same file, then add `cold:` (design D2). Verify S1. Oracle: a `cold:` build that finds a seeded dependency fails S1. {tokens: 10000}
