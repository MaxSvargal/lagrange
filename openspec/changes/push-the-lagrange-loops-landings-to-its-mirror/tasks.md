## 1. The landing check

- [ ] 1.1 Write `coding-loop/FR-893/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/land_unpublished_base_test.exs`, over a bare `origin` in the test's tmp dir with a `:grade` that counts its runs; S1 is red on the base. Then add the check of design D2 to `Lagrange.Loop.Land`. {tokens: 40000}
  Fault-injection: the check compares the local base with itself.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/land_unpublished_base_test.exs test/lagrange/loop/runner_land_push_test.exs` green, S1 red on the base.

## 2. The setting

- [ ] 2.1 Write `coding-loop/FR-892/S1` and `S2` first in `ops/test/loop_push_setting_test.exs`, each reading the repository's `.gatehouse.exs` in a child process with and without the variable; S1 is red on the base. Then set `loop: [push:]` in `.gatehouse.exs` by design D1. {tokens: 20000}
  Fault-injection: the setting reads another variable name.
  Verify: `cd ops && MIX_DEPS_PATH="$PWD/../deps" mix test test/loop_push_setting_test.exs` green, S1 red on the base.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate push-the-lagrange-loops-landings-to-its-mirror --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
