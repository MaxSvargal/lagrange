## 1. The probe row

The unit the probe checks is the account's nightly proof,
`lagrange-green-full.timer` and the `lagrange-green-full.service` it
starts (`deployment/FR-258`, `deployment/FR-295`). `0ee6d3041`
(2026-11-11) retired `lagrange-green.path`, its service, its retry
timer and the mirror's `post-receive` request; the loop_host role now
deletes them, so no host has a `PathChanged` to check.

- [ ] 1.1 Write the test first in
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
- [ ] 2.2.1 For each default of the `loop_host` role on 2.1's list,
  override it into the test's `tmp_dir` in every
  `packages/lagrange_host/test/loop_host_*_test.exs` that renders or
  runs the role, starting with `lagrange_loop_pool_sudoers` (already
  overridden in `loop_host_green_proof_test.exs`,
  `loop_host_lane_gate_test.exs` and `loop_host_prepush_queue_test.exs`;
  add it wherever else the role runs). Verify the `loop_host_*` tests
  pass and each overrides every `loop_host` default on the list.
- [ ] 2.2.2 For each default of the `accounts`, `backups` and
  `alerting` roles on 2.1's list, override it into the test's
  `tmp_dir` in every test that renders or runs those roles. Verify
  those tests pass and each overrides every default of its role on
  the list.
- [ ] 2.2.3 For each remaining default on 2.1's list (the other roles
  under `priv/ansible/roles` and the defaults in
  `packages/lagrange_host/lib`, such as `playbook.ex` and
  `deploy.ex`), override it into the test's `tmp_dir` in every test
  that renders or runs it. Verify those tests pass and no default on
  the list is left without an override; the guard of 2.3 grades all
  three parts.
- [ ] 2.3 After 2.2.3, add a guard test that runs the role tests with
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
