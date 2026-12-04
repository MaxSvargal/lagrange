## 1. The wrapper signals its child's process group

- [x] 1.1 Make muontrap's child lead its own process group and signal that group on cancellation, then sweep what is left of it after the child exits. Verify: on the Ubuntu 24.04 dev server and on macOS, `delegated_cancellation_test.exs`, `delegated_confinement_test.exs` and `delegated_termination_test.exs` pass, and the whole `lagrange_model_access` suite passes on the server.
  Fault-injection: packages/vendor/muontrap/c_src/muontrap.c -- set `child_pgid = 0` instead of `child_pgid = pid` in fork_exec
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/delegated_cancellation_test.exs -- "a foreground child the shell forks rather than execs is reaped"
- [x] 1.2 Never turn a group id of 0 or 1 into `kill(0)` or `kill(-1)`. Verify: the harness case in `wrapper_signal_test.exs` records `42 42 -42 -42 -42`.
  Fault-injection: packages/vendor/muontrap/c_src/muontrap.c -- changed `child_pgid > 1` to `child_pgid > 0` in signal_child
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/wrapper_signal_test.exs -- "the group signal targets only a group the child leads"

## 2. The narrowed egress leaves nothing behind

- [x] 2.1 Assert that a cancelled narrowed-egress launch leaves neither its child, its confiner nor either `socat` half, and that the bridge was running before the cancel. Verify: on the dev server the test fails without 1.1 ("the loopback bridge outlived its launch") and passes with it.
  Fault-injection: packages/vendor/muontrap/c_src/muontrap.c -- reverted 1.1 (the wrapper signals only the child's pid)
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/delegated_confinement_test.exs -- "a narrowed-egress launch leaves neither its child nor its bridge"

## 3. Follow-ups

- [ ] 3.1 Make `ex_sandbox`'s outer bridge shell run its EXIT trap on `SIGTERM`, so a cancelled narrowed launch removes its socket directory. Verify: after `delegated_confinement_test.exs` on Linux, no new `ex_sandbox-*` directory is left under the temp dir.
- [x] 3.2 Once SCR-001 is decided, bring `015-FR-011` and its S2 scenario in line through a spec delta, and link S1 and S2 to the tests in 1.1 so they leave `ops/baselines/unlinked_scenarios.baseline`. {no-behavior: spec text and test links only}

- [x] 3.3 On Linux, reap a descendant that calls `setsid`: make the wrapper a child subreaper with `PR_SET_CHILD_SUBREAPER` (or place the launch in a cgroup where the host has one) and kill what reparents to it after the child exits. Verify: a test whose child starts `setsid sleep N` leaves no `sleep` after cancellation on the dev server, and the macOS row still records the limit.
  Fault-injection: packages/vendor/muontrap/c_src/muontrap.c -- drop the `sweep_adopted()` call after `kill_child_nicely(pid)` in main (planned; the lane ran no tests)
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/delegated_cancellation_test.exs -- "a descendant that calls setsid is reaped by the subreaper wrapper"
- [x] 3.4 Remove leftover empty `/tmp/ex_sandbox-*` directories: besides 3.1, sweep a directory older than the launch that created it when the next launch starts. Verify: after ten cancelled narrowed launches on Linux, `ls /tmp/ex_sandbox-*` lists none.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/cli/launch.ex -- drop the `mtime < cutoff` guard in sweep_bridge_dirs/2 (planned; the lane ran no tests)
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/bridge_dir_sweep_test.exs -- "a recent, a non-empty and an unrelated directory are kept"

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate reap-a-cancelled-runs-process-group --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
