## 1. Canary

- [x] 1.1 Write `ops/test/canary_cache_test.exs` first for `testing/FR-1063/S1` and `S2` over a fixture Lagrange repository with a bare `origin` whose `main` moves; S1 is red on `main`, where the stamp ignores the base. Then widen `Ops.Canary.stamp/1` by design D1. Verify S1 and S2, and that `testing/FR-295/S1` and `S2` still pass. Oracle: a stamp holding only the head commit passes S2 and S1 alike when the fixture moves the base without a new head commit, so S1 moves only `origin/main`.
  Verified: `mix test test/canary_cache_test.exs test/canary_test.exs` in `ops`, 33 passed; S1 red before the change with the stamp `fixture=<sha>`.
  Fault-injection: ops/lib/canary.ex -- the stamp held only the product heads, as on `main`
  Caught-by: ops/test/canary_cache_test.exs -- "a stamp recorded for one base does not match once origin/main moves the base"
- [x] 1.2 Write `testing/FR-1064/S1` and `S2` first in `ops/test/canary_removed_package_test.exs`: a fixture umbrella product with `apps/testkit/mix.exs` naming the removed package, and one with only `fixtures/old/mix.exs` naming it. S1 is red on `main`, where the `test` prefix skips the app, and S2 is red, where `fixtures/` is read. Then read projects by design D2. Verify S1, S2 and `testing/FR-1043/S1` to `S3`. Oracle: listing every tracked `mix.exs` except `deps/` passes S1 and fails S2.
  Verified: `mix test test/canary_removed_package_test.exs` in `ops`, 7 passed; S1 and S2 red before the change (S2 refused naming `fixtures/old/mix.exs:9`). The FR-1043 fixture product gained the root `mix.exs` with `apps_path: "apps"` that the new reader needs.
  Fault-injection: ops/lib/canary.ex -- the reader of `main`, every tracked `mix.exs` outside `test*`, `priv` and `deps`
  Caught-by: ops/test/canary_removed_package_test.exs -- "an umbrella app whose directory starts with test is read and refuses the push", "a mix.exs outside the root project and its apps_path is not the product"
- [ ] 1.3 Write `testing/FR-1065/S1` first in `ops/test/canary_test.exs`, counting fetches through a fixture remote's `post-upload-pack` hook or a wrapped `git` on the PATH; it is red on `main` with two fetches each. Then share one fetch per run by design D3. Verify S1 and `testing/FR-1043/S3`. Oracle: caching the fetch across runs instead of within one passes S1 and serves a stale product to the next push, so S1 runs `mix prepush` twice with the product's `main` moved between the runs and asserts the second run's checkout holds the new head.
- [ ] 1.4 Write `testing/FR-1066/S1` to `S3` first in `ops/test/canary_test.exs`; S1 and S2 are red on `main`. Then read the shipped files by design D4. Verify S1 to S3 and `testing/FR-1044/S1` and `S2`. Oracle: counting any path under the package directory passes S1 and S2 and fails S3.

## 2. Worktree preparation

- [ ] 2.1 Write `testing/FR-1067/S1` first in `packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs` with a fake `mix` on the PATH whose `compile` blocks on a fifo, sending `SIGHUP` and then `SIGTERM` to the hook's process group after it returns; red on `main`, where `SIGTERM` stops the steps. Then start the steps by design D5. Verify S1 and `testing/FR-1003/S4`. Oracle: `nohup` alone passes a `SIGHUP`-only version of S1, so S1 sends both signals.
- [ ] 2.2 Write `testing/FR-1069/S1` and `S2` first in the same test file and in `ops/test/seed_builds_test.exs`; S1 is red on `main`, where the hook skips `mix compile`. Then write and read the step list by design D7, in the script and in `Ops.Lanes`. Verify S1, S2, `testing/FR-1003/S5` and `S6`, and `testing/FR-1045/S3`. Oracle: writing the full step list from the lane preparation passes S2 and fails S1.
- [ ] 2.3 Write `testing/FR-1068/S1` first in `ops/test/prepare_worktree_test.exs` over a linked worktree of a fixture repository with no `deps/`; red on `main` with `Unchecked dependencies`. Then move the clone into `ops/scripts/prepare_deps.exs` and call it from the alias function by design D6. Verify S1 and `testing/FR-1045/S1` to `S3`. Oracle: preparing only inside `Ops.Lanes.prepare/2` passes `testing/FR-1045/S1` and fails S1, because the root project is loaded before any lane runs.
- [ ] 2.4 Remove the undefined-function warning of `Ops.Lanes.db_connections/0` by design D8. Verify that `MIX_ENV=test mix compile --force --warnings-as-errors` in `ops` passes after `rm -rf _build/test/lib/lagrange_test_kit`, and that `mix gatehouse.layers` passes. Oracle: the warning appears only when the test kit compiles after `ops`, so a run that keeps the test kit's build passes on `main` too; removing its build first is what makes the check fail on `main`.
  {no-behavior: a dependency declaration or a read moved to run time; the value returned does not change}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate close-the-push-guard-and-worktree-gaps --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
