## 1. The probe row

The unit the probe checks is the account's nightly proof,
`lagrange-green-full.timer` and the `lagrange-green-full.service` it
starts (`deployment/FR-258`, `deployment/FR-295`). `0ee6d3041`
(2026-11-11) retired `lagrange-green.path`, its service, its retry
timer and the mirror's `post-receive` request; the loop_host role now
deletes them, so no host has a `PathChanged` to check.

- [x] 1.1 Write the test first in
  `packages/lagrange_host/test/host_converge_loop_probe_test.exs`
  with fixture user units for one prepush mirror: a
  `lagrange-green-full.service` whose `ExecStart` names another
  mirror makes the probe print a `fail` row naming both mirrors; the
  right mirror, with `lagrange-green-full.timer` linked under
  `timers.target.wants`, prints `ok`; a missing service, or a timer
  that is not linked under `timers.target.wants`, prints `fail`. Then
  add the row to the loop probe, reading the units through one
  `systemctl --user show` call per mirror. Verify the four cases.
  Oracle: a probe that checks only that the timer is enabled passes
  `ok` and fails the wrong-mirror case.
  Verified: the five new tests red first (no `proof` spec, no `systemctl` call), then `host_converge_loop_probe_test.exs` 8 passed; `shellcheck priv/bin/probe-loop.sh` clean. A row with `prepush: true` sends `proof|REPO|MIRROR`; the script reads `lagrange-green-full.service` and `timers.target` in one `systemctl --user show`.
  Fault-injection: the mirror comparison in the `proof)` case of `probe-loop.sh` never fails.
  Caught-by: `host_converge_loop_probe_test.exs` "a service on another mirror fails naming both mirrors".
- [ ] 1.2 Make `mix lagrange.loop status` show a failing row. Verify
  with a status test over the same fixture (a
  `lagrange-green-full.service` naming another mirror) that the
  `fail` row is printed and the exit code is the one a failing probe
  row gives elsewhere.

## 2. Role tests off the real host

- [ ] 2.1 Audit `packages/lagrange_host/lib` and the roles under
  `priv/ansible` for every default that points under `/etc`,
  `/usr/local`, `/srv` or a real home; record the list in design.md
  or the task's note. Verify: the list is complete against `git grep
  -n -E '"/(etc|usr/local|srv)|user_home'` over those paths.
  {no-behavior: an audit; no logic}
- [ ] 2.2 For each default found, override it into the test's
  `tmp_dir` in every test that renders or runs it, starting with
  `lagrange_loop_pool_sudoers`. Verify with the guard of 2.3.
- [ ] 2.3 Add a guard test that runs the role tests with
  the real paths made unwritable (or watched) and fails when one is
  touched. In `packages/lagrange_host/test/local_play_test.exs` and
  the guard, write no application environment (the `put_env` source
  rule, `docs/agents/testing-practices.md` P4): add
  `{:lagrange_test_kit, path: "../lagrange_test_kit", only: :test}`
  to `packages/lagrange_host/mix.exs`, make
  `LagrangeHost.Config.converged_marker/0` read a value set by
  `LagrangeTestKit.Config.with_config/2` first when compiled for
  `:test`, as `Lagrange.Config` does, and replace each
  `Application.put_env` and `delete_env` of `:converged_marker`, and
  the `on_exit` that restores it, with
  `LagrangeTestKit.Config.with_config(:lagrange_host, converged_marker: marker)`.
  Oracle: reverting the override of `lagrange_loop_pool_sudoers`
  fails the guard.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec
  validate keep-host-probes-and-role-tests-off-the-real-host
  --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
