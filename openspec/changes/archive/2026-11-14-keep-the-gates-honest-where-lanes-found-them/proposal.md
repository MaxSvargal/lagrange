## Why

Lanes of 2026-11-13 found five defects in the gates and the tests behind them. Each one cost a lane a red hand-back that was not its own.

- **`shellcheck` skips shell scripts with no extension.** The planner of `testing/FR-1134` selects `.sh` files only, and a whole run lists `git ls-files -- *.sh`, so `roles/loop_host/files/lagrange-lane-gate` is "unaffected by the diff" however it changes.
- **`ansible-lint.sh` prints the collection install.** `ansible-galaxy` writes `community.general:10.7.0 was installed successfully` to the script's output, and the gate reads each line of that output as a finding. The install runs only when the worktree has no matching `.collections`, which a hand-back trial worktree never has, so the step passes in the lane and fails in the trial.
- **A package test that tags `:tmp_dir` plainly loses its directory to a sibling run.** ExUnit keeps `tmp/<module>/<test>` under the package and removes it before the test. The seeded repeats of a push and of the hand-back trial run one suite side by side, so two runs delete each other's files (`File.rm_rf!` with "file already exists", `runs.count` unreadable). `Gatehouse.Tests.TmpDir.run/0` is the repository's answer; 145 test files in ten packages still tag plainly.
- **Two `HostProbeLoopTest` tests fail when `CLAUDE_CONFIG_DIR` is set** (`deployment/FR-255/S4`). Every agent session sets it, and the probe script reads the plugin list from it, so the test depends on the caller's environment.
- **A living requirement names what Lagrange does not hold.** `verification/FR-061` names `PhoenixTest.Playwright`, which `Gatehouse.OpenSpec.SpecRefs` reports. `catch-on-commit-what-the-push-catches` already removes the requirement (its task 4.2); this change adds nothing for it.

## What Changes

- `testing/FR-1259`: the `shellcheck` step takes a file with no extension whose first line is an `sh`, `bash`, `dash` or `ksh` shebang, in the planner and in a whole run.
- `testing/FR-1260`: `ops/scripts/ansible-lint.sh` prints nothing of the collection install when it succeeds, and the whole of it when it fails.
- `testing/FR-1261`: no package test tags `:tmp_dir` without `Gatehouse.Tests.TmpDir.run()`. The 145 files are moved, and an ops test fails the next plain tag.
- `HostProbeLoopTest` clears `CLAUDE_CONFIG_DIR` for the commands it runs. Test support only.

## Non-Goals

- `verification/FR-061` (see Why).
- Teaching `lagrange_gen`'s test hygiene rule or the usage rules to advise `TmpDir.run()` to products. They advise `@tag :tmp_dir` for a product's own suite, which runs alone.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1259`, `testing/FR-1260` and `testing/FR-1261`.

## Impact

- `packages/gatehouse/lib/gatehouse/shellcheck.ex` and `lib/gatehouse/planner/diff.ex`.
- `ops/scripts/ansible-lint.sh`.
- 145 test files under `packages/*/test` (the tag only), `packages/lagrange_host/test/host_probe_loop_test.exs`, and the new `ops/test/gates/package_tmp_dir_run_test.exs`.
