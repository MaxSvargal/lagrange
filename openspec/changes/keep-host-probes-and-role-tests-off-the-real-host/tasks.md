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
- [x] 1.2 Verify with a `mix host.probe --loop` test over the same
  fixture (a `lagrange-green-full.service` naming another mirror) that
  the `fail` row is printed and the task exits 1, as a failing probe row
  does elsewhere (SCR-001).
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step

## 2. Role tests off the real host

- [x] 2.1 Audit `packages/lagrange_host/lib` and the roles under
  `priv/ansible` for every default that points under `/etc`,
  `/usr/local`, `/srv` or a real home; record the list in design.md
  or the task's note. Verify: the list is complete against `git grep
  -n -E '"/(etc|usr/local|srv)|user_home'` over those paths.
  {no-behavior: an audit; no logic}
  Verified: the task's `git grep` gives 90 hits over `packages/lagrange_host/lib` and `priv/ansible`; it matches quoted paths only, so the role defaults were read with `git grep -n -E '^[a-z_]+: *"?(/etc|/usr/local|/srv|/home|/root|~)' -- 'priv/ansible/roles/*/defaults/main.yml'` as well (104 defaults). The list, by role:
  - access: `lagrange_sshd_dropin`
  - accounts: `lagrange_restore_env_file`
  - alerting: `lagrange_alert_script`, `lagrange_alert_env_file`, `lagrange_observe_env_file`
  - backups: `lagrange_backup_tls_pem`, `lagrange_backup_rehearsal_env`, `lagrange_backup_pgbackrest_conf`, `lagrange_backup_rclone_env`, `lagrange_backup_restic_env`, `lagrange_backup_unlock`
  - confinement: `lagrange_aa_dir`
  - console: `lagrange_console_env_file`, `lagrange_console_caddy_dir`
  - databases: `lagrange_pgdg_keyring`, `lagrange_pgdg_list`, `lagrange_apt_sources_dir`, `lagrange_pg_etc`, `lagrange_pg_dump_bin`
  - drift: `lagrange_drift_runner`, `lagrange_drift_script`
  - escrow: `lagrange_escrow_env_file`
  - firewall: `lagrange_nft_conf`
  - host_context: `lagrange_secrets_dir`, `lagrange_toolchain_as`
  - loop_host: `lagrange_loop_pool_sudoers`, `lagrange_loop_worktree_owners`, `lagrange_loop_operator_home`, `lagrange_loop_operator_sudoers`, `lagrange_loop_operator_wrapper`, `lagrange_loop_operator_conf`, `lagrange_loop_mirror_root`, `lagrange_loop_check_host_key`, `lagrange_loop_heavy_seats`, `lagrange_loop_insteadof_file`, `lagrange_loop_converged_marker`, `lagrange_loop_source_file`, `lagrange_docker_keyring`, `lagrange_docker_list`, `lagrange_subuid_file`, `lagrange_subgid_file`, `lagrange_loop_as`, `lagrange_loop_prepush`, `lagrange_loop_browser`, `lagrange_loop_green`, `lagrange_loop_stable_tag`, `lagrange_loop_canary`, `lagrange_verdicts_writer`, `lagrange_verdicts_reader`, `lagrange_verdicts_units`, `lagrange_loop_prepush_dir`, `lagrange_loop_logs_dir`, `lagrange_loop_lane_gate`, `lagrange_loop_lane_gate_dir`, `lagrange_loop_rehearse`, `lagrange_loop_rehearse_dir`, `lagrange_serve_etc`, `lagrange_serve_script`, `lagrange_serve_sudoers`, `lagrange_serve_units`, `lagrange_serve_caddyfile`, `lagrange_serve_sites`, `lagrange_steward_etc`, `lagrange_steward_sudoers`, `lagrange_steward_unit_dir`, `lagrange_hex_cache`, `lagrange_hex_deps_get`, `lagrange_hex_cache_tmpfiles`, `lagrange_hex_cache_units`, `lagrange_hex_cache_owner_home`, `lagrange_loop_scratch`, `lagrange_loop_scratch_tmpfiles`, `lagrange_loop_scratch_units`, `lagrange_loop_journald_dropin`, `lagrange_browser_aa_dir`, `lagrange_fleet_key`, `lagrange_fleet_known_hosts`, `lagrange_fleet_ssh_config`, `lagrange_fleet_seats`
  - objects: `lagrange_garage_bin`, `lagrange_garage_conf`, `lagrange_garage_unit`, `lagrange_release_env`
  - platform: `lagrange_epmd_names_bin`, `lagrange_status_reader`, `lagrange_host_ledger`, `lagrange_host_subuid`, `lagrange_platform_migrator_env`, `lagrange_release_env_file`, `lagrange_caddy_list`, `lagrange_caddy_env`, `lagrange_caddy_file`, `lagrange_caddy_sites`, `lagrange_marker_root`, `lagrange_marker_dir`, `lagrange_marker`, `lagrange_host_marker`
  - toolchain: `lagrange_toolchain_link_dir`, `lagrange_toolchain_locale_file`, `lagrange_mise_keyring`, `lagrange_mise_list`, `lagrange_mise_config`
  - wireguard: `lagrange_wg_dir`, `lagrange_wg_nft_dir`
  - `lib`: `LagrangeHost.Config` `@converged_marker` (/etc/lagrange/host-converged), `LagrangeHost.Fleet` `@mirror_root` and `@key`, `LagrangeHost.LoopProbe` `@source_file`, `@lagrange_as` and the mirror root, `LagrangeHost.Playbook` `lagrange_mise_config`, `lagrange_mise_keyring` and `lagrange_mise_list`, the status reader of `LagrangeHost`, `LagrangeHost.Deploy` and `LagrangeHost.Molecule` state dirs and `LagrangeHost.Proxy` control path under the home, `mix host.fleet` config home and key, `mix host.probe` sandbox and descriptor tools, `mix host.serve_link` script.
- [x] 2.2 For each default found, override it into the test's
  `tmp_dir` in every test that renders or runs it, starting with
  `lagrange_loop_pool_sudoers`. Verify with the guard of 2.3.
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step
- [x] 2.3 Add a guard test that runs the role tests with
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
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec {tier: standard}
  validate keep-host-probes-and-role-tests-off-the-real-host
  --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate keep-host-probes-and-role-tests-off-the-real-host --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
