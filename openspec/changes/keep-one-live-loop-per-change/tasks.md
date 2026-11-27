## 1. The loop's states

- [ ] 1.1 Write `coding-loop/FR-294/S1` and `coding-loop/FR-294/S2` first in `packages/lagrange_loop/test/lagrange/loop/live_loop_test.exs`; red while `finish` overwrites any outcome and a nil outcome is live. Then add the state machine, its error return and the migration's `outcome` part by design D4 and D5, and change `live`, `gc.ex`, `log.ex` and every `Ash.update!` caller of `finish` to handle the error. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 50000}
  Fault-injection plan: drop the possible-move check so the refused move raises; S1 fails on the raise. Return `:ok` on a refused move; S1 fails on the missing error.
  Oracle: the row's `outcome` read back from the database, not the action's return value.

## 2. One live loop per change

- [ ] 2.1 Write `coding-loop/FR-293/S1`, `coding-loop/FR-293/S2` and `coding-loop/FR-293/S5` first in `live_loop_test.exs`, S2 with two `Task.async` starts on separate sandbox connections; red while both record and while `waiting` gives the lease back. Then add `Lease`, the `start` and `finish` changes, `park` and `resume`, and the `refused` action by design D1, D2 and D4. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/live_loop_test.exs`. {tokens: 60000}
  Fault-injection plan: remove the identity from `Lease`; S2 records two loops. Give the lease back on `park`; S5 records a second loop.
  Oracle: `SELECT count(*) FROM loops WHERE outcome IN ('running','waiting') AND 'C' = ANY(changes)` is 1.
- [ ] 2.2 Write `coding-loop/FR-293/S3` first in `packages/lagrange_loop/test/lagrange/loop/simulation_test.exs` with the `duplicate_tick` fault kind of design D9; red while the second tick raises or starts C. Then handle the refusal in `Watch.launch/7` by design D3. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 30000}
  Fault-injection plan: let `launch/7` use `Ash.create!`; S3 fails on a crashed tick.
  Oracle: `World.check!/2` after each tick, and the event count.
- [ ] 2.3 Write `coding-loop/FR-293/S4` first in `live_loop_test.exs` with two loops inserted as running before the migration; red while both stay live. Then add the lease backfill and the duplicate stop by design D5. Verify as in 2.1. {tokens: 40000}
  Fault-injection plan: finish the duplicate before keeping its diff; S4 fails on the missing ref.
  Oracle: the run's ref tree holds the uncommitted file.

## 3. Lease liveness and fencing

- [ ] 3.1 Write `coding-loop/FR-301/S1`, `coding-loop/FR-301/S2` and `coding-loop/FR-301/S4` first in `packages/lagrange_loop/test/lagrange/loop/lease_test.exs`, with lease times written directly; red while the orphan pass reads only process ids. Then add the keeper, `renew`, the expiry rules of `park` and `resume`, and the lapse sweep by design D6. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/lease_test.exs`. {tokens: 50000}
  Fault-injection plan: let the sweep take `waiting` loops whose `expires_at` is nil as lapsed; S4 fails on the reap.
  Oracle: the `reaped` events and the lease rows read back from the database.
- [ ] 3.2 Write `coding-loop/FR-301/S3` first in `lease_test.exs`, with A's runner holding epoch 1 after B took epoch 2; red while A's write lands. Then add the `epoch` argument and its check to the runner's store actions by design D7. Verify as in 3.1. {tokens: 50000}
  Fault-injection plan: check the epoch outside the action's transaction, with a lease move between check and write; S3 fails on the changed run.
  Oracle: the run's state and B's row read back, and the `fenced` event's epochs.

## 4. Backoff

- [ ] 4.1 Write `coding-loop/FR-302/S1`, `coding-loop/FR-302/S2` and `coding-loop/FR-302/S3` first in `packages/lagrange_loop/test/lagrange/loop/backoff_test.exs`, with loop rows and `finished_at` written directly; red while the watch starts C at once. Then add `finished_at` and the start check by design D8, and the deadline in `status`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/backoff_test.exs`. {tokens: 40000}
  Fault-injection plan: count every `failed` loop of C, not the leading ones; a `converged` loop between failures leaves the wait long and a test of the reset fails. Apply the check in `Runner.start/7`; S3 fails on the refused run.
  Oracle: the loop rows the watch created, not its log.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `mix openspec.check`. Verify both green.
