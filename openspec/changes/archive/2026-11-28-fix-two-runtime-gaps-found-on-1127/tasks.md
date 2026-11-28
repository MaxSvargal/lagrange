## 1. A lost gateway's sandboxes are restarted or not released

- [x] 1.1 Write `packages/lagrange_hosting/test/lagrange/hosting/beam/release_on_loss_test.exs` first. A gateway with two active placements is marked unavailable.
  - When the restart insert succeeds, both placements are released and two `RestartSandbox` jobs are queued.
  - When the queue insert fails for the second sandbox (an injected `Oban` failure through the test's Oban config or a unique conflict set up for it), `mark_unavailable` returns an error, the gateway's state is unchanged, both placements stay active, and no job is queued.

  The second case is red on `main`. Then move the release and the inserts to `Ash.Changeset.after_action/2` and return the first insert error as the action's error. Verify the new test and `cd packages/lagrange_hosting && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/hosting/limits_test.exs`. {tokens: 45000}
  Fault-injection plan: put the work back in `after_transaction`; the second case finds the placements released.
  Fault-injection: ran the failing-insert case with the work in `after_transaction` (the code on `main`); `mark_unavailable` raised after the commit instead of returning an error.
  Caught-by: the failing-insert case in `packages/lagrange_hosting/test/lagrange/hosting/beam/release_on_loss_test.exs`.

## 2. A dead caller's connection closes

- [x] 2.1 Write a test first, in `packages/lagrange_hosting/test/lagrange/hosting/data_store/connection_test.exs`: a process opens a connection through `Connection.start_connection/1` and is killed without `close/1`; within a bounded wait the owner process and the connection process are gone. It is red on `main`. Then make the owner monitor the caller and exit on its `:DOWN` as on `:close`. Verify the test and the package's data-store tests. {tokens: 30000}
  Fault-injection plan: drop the `:DOWN` clause; the owner outlives the killed caller and the test fails.
  Fault-injection: dropped the `:DOWN` clause; the owner outlived the killed caller and the test failed after its 5-second wait.
  Caught-by: `packages/lagrange_hosting/test/lagrange/hosting/data_store/connection_test.exs`.

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.task_commit fix-two-runtime-gaps-found-on-1127 --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
