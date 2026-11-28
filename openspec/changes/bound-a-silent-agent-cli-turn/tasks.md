## 1. A silent turn ends

- [x] 1.1 Write `packages/lagrange_loop/test/lagrange/loop/agent/silent_turn_test.exs` first. A fake CLI script prints one `stream-json` line and then sleeps, and the turn runs with a deadline of a fraction of a second (the test passes the deadline in milliseconds through the turn's options):
  - the turn returns `{:error, {:agent_silent, _, _}}` within twice the deadline, and the script's process is gone;
  - a script that prints a line at each interval shorter than the deadline and then exits 0 with a result is not stopped;
  - with no deadline (`nil`) the second script's run is unchanged.

  The first case is red on `main` (it waits for the test's own timeout). Then add the `after` clause to `collect/5`, reset on every line, and read the deadline from `loop: [silent_minutes:]` through the turn's options. Verify the new test and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/record_turn_test.exs test/lagrange/loop/answer_fault_test.exs`. {tokens: 45000}
  Fault-injection plan: start the deadline once per turn instead of per line; the second case is stopped and fails.
  Fault-injection: started the deadline once per turn instead of per line; the interval case was stopped as silent and failed.
  Caught-by: the interval case in `packages/lagrange_loop/test/lagrange/loop/agent/silent_turn_test.exs`.
- [x] 1.2 Document `silent_minutes:` in `Lagrange.Loop.Config`'s moduledoc next to `slot_wait_minutes:` and add it to the defaults. Verify `mix gatehouse.step package_surface` and the config tests. {no-behavior: a documented default} {tokens: 10000}

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit bound-a-silent-agent-cli-turn --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
