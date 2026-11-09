## 1. The in-repo product

- [x] 1.1 Write `testing/FR-1176/S1` to `S4` first in `ops/test/canary_test.exs`; each is red on main (a `path:` product raises `KeyError` on `:ref`, the canary file names no `example`). Then copy a `path:` product from `HEAD` into its own repository, stamp it by its tree, and set `GATEHOUSE_PATH` (design D1 to D3). Verify: `cd ops && mix test test/canary_test.exs` passes.
  Fault-injection plan: ops/lib/canary.ex -- drop the `git init` and `git add` of `copy/3`, caught by ops/test/canary_test.exs -- "a push that removes a package an in-repo product names is refused".
  Fault-injection plan: ops/lib/canary.ex -- drop `GATEHOUSE_PATH` from the build env, caught by ops/test/canary_test.exs -- "a product declared by a path in the checkout is built from the commit under test, with no clone".
- [x] 1.2 Name the example in `ops/canary.exs`, blocking, and record its cost (design D4, Measurements). Verify: S4 passes, and `Ops.Canary.run/3` on the example alone prints `ok example test`.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate build-the-example-product-in-the-canary --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
