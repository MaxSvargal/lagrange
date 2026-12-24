## 1. Prebuilt passes

- [ ] 1.1 Write `deployment/FR-2204/S1` and `S2` first in `packages/lagrange_host/test/steward_prebuilt_test.exs` (S1 on the rendered units, S2 with a held lock file and a fixture project), red on the base, whose units compile. Then add the build directory of design D1 to `steward_checkout.yml` and the unit templates. Fault-injection plan: name the build directory by `mix.lock` alone; a HEAD move without a lock change runs the old build and S1's path check fails. Oracle: starting with `--no-compile` but without the build path compiles into `_build` and S2 waits. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/steward_prebuilt_test.exs` green.

## 2. Through the helper

- [ ] 2.1 Write `deployment/FR-2205/S1` first in the same file, red on the base, whose units run `/bin/sh -lc`. Then start every command of the three units through `lagrange-as` (design D2). Fault-injection plan: change `ExecStart` only; `ExecCondition` still bypasses the helper and S1 fails. Oracle: a unit that sets `MISE_CACHE_DIR` itself instead of the helper fails S1. {tokens: 15000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/steward_prebuilt_test.exs test/lagrange_as_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate run-each-steward-pass-on-a-prebuilt-tree --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
