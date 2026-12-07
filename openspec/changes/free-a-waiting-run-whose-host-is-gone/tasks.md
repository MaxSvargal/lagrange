## 1. Behaviour

- [x] 1.1 (`coding-loop/FR-2237`) Write `coding-loop/FR-2237/S1` and `S2` first in `packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs`, red on the base. Then `Runner.restore_worktree` takes a slot of this host's pool for a gone worktree outside it, else ends the run through `Inbox.abandon_run/3` and settles its loop; `abandoned` joins the task run states and loop outcomes. Fault-injection plan: drop the re-home branch of `restore_worktree`; S1 and S2 fail with `could not make directory`. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/free_a_waiting_run_whose_host_is_gone_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the `pool && Path.dirname(path) != Path.expand(pool.dir) -> rehome(...)` branch of `restore_worktree` became never taken
  Caught-by: packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs:59 -- "an answer re-homes a run whose slot root is another host's"
  Result: the same edit also failed "an answer abandons a run whose kept work is gone too"; both raised `could not make directory ... permission denied`, the incident's error.
- [x] 1.2 (`coding-loop/FR-2239`) Write `coding-loop/FR-2239/S1` and `S2` in the same file, red on the base. Then `Stop.run/3` with `release: true` on a loop that ended `waiting` abandons its waiting runs and finishes it `stopped`. Fault-injection plan: never take the ended-waiting branch; S1 fails. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/free_a_waiting_run_whose_host_is_gone_test.exs test/lagrange/loop/stop_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stop.ex -- `with true <- opts[:release] == true` became `with true <- false`
  Caught-by: packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs:90 -- "stop --release frees a loop that ended waiting"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate free-a-waiting-run-whose-host-is-gone --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000}
