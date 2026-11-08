## 1. The checkout follows the mirror

- [x] 1.1 Write `deployment/FR-253/S1` to `S3` first in `packages/lagrange_host/test/loop_host_checkouts_test.exs`, red with no fast-forward step. Then add the fast-forward and the warnings to `roles/loop_host/tasks/repo.yml` by design D6. Verify S1 to S3. Oracle: the checkout's `HEAD` equals the mirror's `develop` in S1, and equals its old value with the named reason in each S2 case.
  Fault-injection: the clean-worktree check removed, and then the dirty case moves nothing only because `merge --ff-only` refuses.
  Caught-by: `loop_host_checkouts_test.exs`, which asserts the warning names `dirty`.

## 2. A failed setup does not fail the converge

- [x] 2.1 Write `deployment/FR-253/S4` first, red while the converge exits non-zero. Then register the setup, set `failed_when: false`, warn and write the stamp only on status 0, by design D7. Verify S4. Oracle: exit 0, a `warning:` with the account, repository and error, no stamp file, and a second converge runs the setup.
  Fault-injection: the stamp task runs whatever the status; the stamp-absent assertion fails.
  Caught-by: `loop_host_checkouts_test.exs`.

## 3. The probe

- [x] 3.1 Write `deployment/FR-253/S5` in `test/host_probe_loop_test.exs`, then compare the stamp with the digests in `priv/bin/probe-loop.sh` by design D8. Verify S5.
  Fault-injection: the comparison removed; the stale clone reads `ok`.
  Caught-by: `host_probe_loop_test.exs`.

## 4. The probe and the account reach a real host

- [x] 4.1 Read `fs.inotify.max_user_watches` from `/proc` in `priv/bin/probe-loop.sh` and put the account's `$HOME/.local/bin` on `PATH` in `lagrange-as.j2` on both branches, by design D9. Verify with `host_probe_loop_test.exs` and `lagrange_as_test.exs`. Oracle: the watches row reads the file with no `sysctl` on `PATH`, and `PATH` leads with `$HOME/.local/bin` once. {scenario: deployment/FR-076/S1}
  Fault-injection: `sysctl` back in the script; the probe test finds no stub for it and fails.
  Caught-by: `host_probe_loop_test.exs`, `lagrange_as_test.exs`.

## 5. The loop unit follows the account's `watch`

- [x] 5.1 Write the host profile with `service: :systemd`, enable and start the unit setup wrote when the row has `watch`, disable and stop it when not, and add a `unit` row to the probe, by design D10. Oracle: `systemctl --user enable --now` runs once for a `watch` row and not again, `disable --now` once for a row without it, a failed enable is a `warning:`, check mode and a failed setup change nothing; the probe prints ok, warn or fail for the unit. {subject: LagrangeHost.LocalPlay.cmd/2/watch-unit}
  Fault-injection: the already-active read removed; the second converge enables again and the count test fails.
  Caught-by: `loop_host_checkouts_test.exs`, `host_probe_loop_test.exs`.

- [x] 5.2 Name the systemd unit's environment file as optional (`EnvironmentFile=-`) and say in setup's note that the unit starts on the agent CLI's own sign-in, by design D11. Oracle: the unit test reads `EnvironmentFile=-<home>/.config/lagrange/loop.env`. {subject: Lagrange.Loop.ServiceUnit.write/2/optional-env-file}
  Fault-injection: the dash removed; the unit test fails.
  Caught-by: `service_unit_test.exs`.

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix openspec.check` and `openspec validate fast-forward-a-loop-checkout-and-record-a-failed-setup --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
