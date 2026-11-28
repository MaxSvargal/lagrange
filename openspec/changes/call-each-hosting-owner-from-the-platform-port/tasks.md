## 1. One hop

- [x] 1.1 Point `PlatformPort.execute_in_sandbox/3` at `Lagrange.Hosting.Interface` and its holder callbacks at `Lagrange.Hosting.Attachments`, point `Lagrange.Hosting.reconcile_sandboxes/1` at `Lagrange.Hosting.Reconcile`, and remove `Interface.reconcile_sandboxes/1`. `packages/lagrange_engine/test/lagrange/engine/attachments_test.exs`, `packages/lagrange_engine/test/lagrange/engine/run_start_test.exs` and `packages/lagrange_hosting/test/lagrange/hosting/reconcile_test.exs` pin the behaviour first. Verify `git grep -n -E 'Hosting\.(reserve|attach|attachment|record_sandbox|record_start|record_restore|detach|backfill_attachments|execute_in_sandbox)\(' -- packages/lagrange_hosting/lib/lagrange/hosting/platform_port.ex` prints nothing, `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test` and `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/attachments_test.exs test/lagrange/engine/run_start_test.exs`. {no-behavior: each callback reaches the same function} {tokens: 25000}

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit call-each-hosting-owner-from-the-platform-port --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
