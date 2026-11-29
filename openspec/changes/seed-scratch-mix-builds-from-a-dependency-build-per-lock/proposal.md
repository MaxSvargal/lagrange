## Why

The two slowest tests Lagrange records compile a scratch product and every
hex dependency it reaches from nothing, in each run that selects them.
`Ops.TestSupport.ScratchProduct.build/2` points the scratch project at the
checkout's `deps` but at an empty build path under the test's tmp
directory (`ops/test/support/scratch_product.ex:43-58`). So Mix compiles
`lagrange_resource` and all of its hex dependencies (Ash, Spark, Reactor,
Ecto and the rest) again in `test` and again in `prod`. The checkout
already holds compiled `_build/test/lib/<dep>` for every one of them, and
the platform already copies such builds into package sub-builds
(`Ops.Lanes.seed_builds/2`, `ops/lib/lanes.ex:161`). The scratch builds do
not use it.

In the dev1 duration store these two tests are the slowest of 10,398:
`ops/test/test_kit_reaches_the_test_build_test.exs` 990 s and
`ops/test/test_kit_build_test.exs` 880 s, 8% of all recorded test time
(23,452 s). Both carry `@moduletag timeout: 1_800_000`
(`ops/test/test_kit_build_test.exs:17`). In a prepush `affected` step each
one is a long pole that ends the step. The measurements are under
design.md, `## Evidence`.

## What Changes

- **`testing/FR-1491`:** a scratch Mix build in a test starts from compiled
  hex dependencies of the same `mix.lock`, Elixir, OTP and `MIX_ENV`: the
  checkout's own `_build/test/lib` for `test`, and for any other
  environment a dependency build kept once per key under the git common
  directory and filled by the first test that needs it.
- **`testing/FR-1492`:** a test that needs a cold build says so with
  `cold: "reason"`, and only then is the build path left empty.

## Non-Goals

- Splitting the long-pole files (`split-the-last-long-pole-test-files`) or
  starting them first (`start-the-long-poles-first`).
- The 33 other test files that run `mix` in a tmp project. They gated
  fixture projects with few or no hex deps and are measured, not changed,
  here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1491` and `testing/FR-1492` (added).

## Impact

`ops/test/support/scratch_product.ex`, `ops/lib/lanes.ex` (reused, not
changed), the two `ops/test/test_kit_*_test.exs` files. A new directory
`<git-common-dir>/lagrange-scratch-deps/<key>/` holds at most the two
newest keys.

## Metric

| Item | Baseline | Target |
|---|---|---|
| `test_kit_reaches_the_test_build_test.exs` | 990 s (MEASURED 2026-11-23, dev1 store) | under 300 s |
| `test_kit_build_test.exs` | 880 s (MEASURED 2026-11-23, dev1 store) | under 300 s after the first run per key |
| Share of recorded test time in the two files | 8% (MEASURED 2026-11-23) | under 3% |
