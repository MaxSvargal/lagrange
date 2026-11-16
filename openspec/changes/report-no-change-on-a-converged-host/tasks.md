## 1. Report only what moved

- [x] 1.1 Write `deployment/FR-414/S1` to `S3` first in `packages/lagrange_host/test/loop_host_no_change_test.exs` (a static unit in the `systemctl` stub, an update stub that moves nothing, a fresh file below the checkout); each red on the base. Then fix `retire.yml`, `loop_plugins.py` and the sharing task of `repo.yml` by design D1 to D3. Verify the three scenarios and the retire, plugin and pool tests. Oracle: a retire script that counts `static` as enabled fails S1.
  Fault-injection: restored each of the three tasks to the base text; the three scenarios failed (retire reported `changed`, the plugin task reported `changed` after an update that moved nothing, the sharing task printed no `repaired:` line and reported `changed`).
  Caught-by: packages/lagrange_host/test/loop_host_no_change_test.exs (deployment/FR-414/S1 to S3), run through `LagrangeHost.LocalPlay` with stub tools.

- [x] 1.2 Isolate the loop_host test case from the environment and rework fix 3 by design D3. In `test/support/loop_host_case.ex` unset `CLAUDE_CONFIG_DIR` for every play and make the `claude` stub refuse a path outside `STUB_HOMES`; in the sharing task of `repo.yml` count an entry unshared only when its group lacks a bit its owner has, its group is wrong, or a directory lacks set-group-ID, repair with `g+r`, `g+w`, `g+x` and `g+s`, and report every repair as `changed`. Write the isolation test (a sentinel `CLAUDE_CONFIG_DIR` stays untouched) and the new `deployment/FR-414/S3` first. Verify `loop_host_no_change_test.exs` and `loop_host_pool_test.exs`. Oracle: a guard that unsets the variable but lets the stub write elsewhere passes the sentinel test only through the stub check.
  Fault-injection: removed the `CLAUDE_CONFIG_DIR` unset and the stub check, and separately restored the rule that demands group write on every entry; the isolation test and `deployment/FR-414/S3` failed (2 of 4 failed).
  Caught-by: packages/lagrange_host/test/loop_host_no_change_test.exs (the isolation test and `deployment/FR-414/S3`); the 0444 and owner-bit cases of `loop_host_pool_test.exs` follow the new rule.
  Open: the writer of the 15 files of `_loop/worktrees/lagrange` at umask 022 is not named by the code read (design D3); they stay one `changed`.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate report-no-change-on-a-converged-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Progress: `mix precommit` exit 0; `openspec validate report-no-change-on-a-converged-host --strict` exit 0; loop_host_no_change and pool tests 17 passed.
