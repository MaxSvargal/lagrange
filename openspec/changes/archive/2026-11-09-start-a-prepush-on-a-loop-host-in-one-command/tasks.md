## 1. The helper and its role tasks

- [x] 1.1 Write `deployment/FR-256/S1` to `S4` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red with no helper. Then add `files/lagrange-prepush`, `templates/prepush.env.j2`, `tasks/prepush.yml` and the defaults by design D1 to D4. Verify S1 to S4. Oracle: the converge writes the settings and the clone, `start` prints the unit, log and exit paths and the log shows fetch, checkout, deps and prepush in order, a second start is refused, `--wait` returns the recorded code.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` -- `[ -z "$running" ] || die` replaced by `true || die`; ran, S3 failed, reverted, green.
  Caught-by: `deployment/FR-256/S3 a start while a unit is active is refused, naming it, and starts nothing`.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate start-a-prepush-on-a-loop-host-in-one-command --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
