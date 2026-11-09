## 1. The converge installs the checkout's plugins

- [x] 1.1 Write `deployment/FR-255/S1` to `S3` first in `packages/lagrange_host/test/loop_host_checkouts_test.exs`, red with no plugin task. Then add `files/loop_plugins.py` and the two tasks in `roles/loop_host/tasks/repo.yml` by design D1 to D3. Verify S1 to S3. Oracle: the stub `claude` log shows `marketplace add` then `install` once, nothing on a second converge, `add` then `update` for a moved marketplace, and a warning with exit 0 for a failure.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/loop_plugins.py` -- `here = False` in place of the known-path comparison; ran, S1 failed, reverted, green.
  Caught-by: `deployment/FR-255/S1 the checkout becomes the marketplace and its enabled plugin is installed once`.

## 2. The probe names a missing skill

- [x] 2.1 Write `deployment/FR-255/S4` in `test/host_probe_loop_test.exs`, then add the `skill` row to `priv/bin/probe-loop.sh` and its spec to `lib/lagrange_host/loop_probe.ex` by design D4. Verify S4. Oracle: ok for a plugin that holds the skill, fail with the next converge command for an account with none.
  Fault-injection: `packages/lagrange_host/priv/bin/probe-loop.sh` -- `if on is True and root:` replaced by `if False:`; ran, both S4 tests failed, reverted, green.
  Caught-by: `deployment/FR-255/S4 the skill from a local copy or an installed enabled plugin is ok, anything else fails`.

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate install-the-checkouts-plugins-for-a-loop-account --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
