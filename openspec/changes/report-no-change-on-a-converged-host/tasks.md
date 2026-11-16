## 1. Report only what moved

- [x] 1.1 Write `deployment/FR-414/S1` to `S3` first in `packages/lagrange_host/test/loop_host_no_change_test.exs` (a static unit in the `systemctl` stub, an update stub that moves nothing, a fresh file below the checkout); each red on the base. Then fix `retire.yml`, `loop_plugins.py` and the sharing task of `repo.yml` by design D1 to D3. Verify the three scenarios and the retire, plugin and pool tests. Oracle: a retire script that counts `static` as enabled fails S1.
  Fault-injection: restored each of the three tasks to the base text; the three scenarios failed (retire reported `changed`, the plugin task reported `changed` after an update that moved nothing, the sharing task printed no `repaired:` line and reported `changed`).
  Caught-by: packages/lagrange_host/test/loop_host_no_change_test.exs (deployment/FR-414/S1 to S3), run through `LagrangeHost.LocalPlay` with stub tools.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate report-no-change-on-a-converged-host --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Progress: `mix precommit` exit 0; `openspec validate report-no-change-on-a-converged-host --strict` exit 0; loop_host_no_change, plugins and pool tests 28 passed.
