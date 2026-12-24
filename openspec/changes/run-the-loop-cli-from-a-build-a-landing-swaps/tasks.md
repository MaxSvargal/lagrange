## 1. The installed build

- [ ] 1.1 Write `coding-loop/FR-2133/S3` first in a new `packages/lagrange_loop/test/lagrange/loop/installed_build_test.exs` with fixture build directories and a fake holder list; it is red on the base, where no installer exists. Then add the installer to `packages/lagrange_loop/lib/lagrange/loop/` (compile a tree into its own directory, rename the `current` link, prune all but the two newest and the held ones) behind `mix lagrange.loop install-build`. Fault-injection plan: prune a held build (caught by S3); write the link in place instead of renaming (caught by S2 in 1.2). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/installed_build_test.exs` green.

## 2. The entry

- [ ] 2.1 {after: 1.1} Write `coding-loop/FR-2133/S1`, `S2` and `S4` first in a new `packages/lagrange_loop/test/lagrange/loop/cli_installed_build_test.exs`, S1 with a held build lock as `cli_build_lock_test.exs` holds one; S1 and S4 are red on the base. Then make the command line of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` callable without Mix, and add the `lagrange-loop` entry to `packages/lagrange_host/priv/ansible/roles/loop_host/files/` that resolves `current` once and starts the VM on it. Fault-injection plan: resolve the link per module load (caught by S2); fall back to `mix compile` with no build (caught by S4). {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/cli_installed_build_test.exs test/lagrange/loop/cli_build_lock_test.exs` green.

## 3. The host

- [ ] 3.1 {after: 2.1} Write a role test in `packages/lagrange_host/test/` that reads the `loop_host` tasks and finds the `lagrange-loop` entry installed and a post-landing unit running `mix lagrange.loop install-build` for each loop checkout; it is red on the base. Then add both to the role, and name `lagrange-loop` in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/tools.md`. Fault-injection plan: drop the unit for the second checkout (caught by the role test). {tokens: 40000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test` on the new test file green.
- [ ] 3.2 {no-behavior: a measurement} Record the p90 seconds of `status`, `inbox` and `log` on host 178 for a day before and a day after 3.1 is converged, with the load, as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: both figures and the command are written there. {tokens: 15000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate run-the-loop-cli-from-a-build-a-landing-swaps --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
