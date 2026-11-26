## 1. Cancel and reattach

- [x] 1.1 Write testing/FR-1502/S1 in
  `packages/gatehouse/test/gatehouse/heavy_run/remote_cancel_test.exs` and S2
  in `packages/gatehouse/test/gatehouse/heavy_run/remote_attach_test.exs`
  first, red on the base; then add `cancel` across the remote hop and the
  loop host script, and reconnect in `attach` `{tokens: 60000}`
  Verify: all four tests red on the base (the run's child in its own process group outlived the cancel; `cancel` was no verb; the attach exited 255 at the drop and 75 for a lost run), green after, with `test/gatehouse/heavy_run`, `heavy_signal_test.exs`, `heavy_cancel_test.exs`, `heavy_hang_test.exs`, `heavy_supersede_test.exs` and `test/mix/tasks/gatehouse_remote_test.exs` green.
  Fault-injection: packages/gatehouse/priv/heavy_guard.pl -- `remember();` dropped from `caught`
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/remote_cancel_test.exs -- "a cancelled run leaves no process, its ticket goes and the next ticket is admitted"
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex -- `window_ms/0` returned 0
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/remote_attach_test.exs -- "an attach whose connection drops once reconnects and exits with the run's code"
  Decision: the guard remembers every process under it at the first signal and signals each, so a BEAM's port programs, in process groups of their own, stop with the run; the loop host's `cancel ID` cancels the heavy tickets the run's log names before it stops the run's unit. A lost or unknown run exits 69; 255 stays for ten minutes without a connection. The script's `cancel` was smoke-run by hand against stubs (the loop host role tests need ansible, absent here).

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean `{tokens: 5000}`
  Verify: `mix precommit` green on base main at aacd5e92a, tree 132ed2d6b326 (source_rules, shellcheck, ansible_lint, role_render ok); `mix openspec.check` exit 0, its warnings on files this change does not touch.
