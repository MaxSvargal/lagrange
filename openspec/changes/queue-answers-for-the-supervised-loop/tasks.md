## 1. The answer queue

- [ ] 1.1 Write `coding-loop/FR-295/S1` first in `packages/lagrange_loop/test/lagrange/loop/answer_queue_test.exs`; red while `answer` runs the turn in the caller. Then add the state, attributes and transitions by design D1 and make the mix task's `answer` call them. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/answer_queue_test.exs`. {tokens: 40000} {tier: standard}
  Fault-injection plan: have `answer` also call `deliver`; S1 fails on the scripted coder's call log.
  Oracle: the `ScriptedAgent` request log is empty after the command.
- [ ] 1.2 Write `coding-loop/FR-295/S2`, `coding-loop/FR-295/S3` and the modified `coding-loop/FR-250/S2` and `coding-loop/FR-250/S3` first, in `answer_queue_test.exs` and `answer_fault_test.exs`; red while the watch ignores `answered` runs. Then add `Dispatch.tick/2` and delivery by design D2. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/answer_queue_test.exs test/lagrange/loop/answer_fault_test.exs`. {tokens: 50000} {tier: standard}
  Fault-injection plan: skip the `deliveries` increment; S3 never hands back. Ignore `deliver_after`; S3 records three faults in three back-to-back ticks.
  Oracle: the branch head read with `git rev-parse` before and after each tick.

## 2. Requests

- [ ] 2.1 Write `coding-loop/FR-303/S1` to `coding-loop/FR-303/S4` first in `packages/lagrange_loop/test/lagrange/loop/request_test.exs`, with the claim held by a test process for S1, S2 and S4; red while `run` and `plan` start loops themselves. Then add `Request`, the dispatcher's request pass, and the mix task's enqueue, claim try and follow by design D2. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/request_test.exs`. {tokens: 60000} {tier: standard}
  Fault-injection plan: let `run` dispatch even while the watch holds the claim; S1 fails on a loop recorded before the tick.
  Oracle: the `loops` rows and their `owner`, read back from the database.

## 3. Turn limits and resumes

- [ ] 3.1 Write `coding-loop/FR-296/S2` and `coding-loop/FR-296/S4` first in `packages/lagrange_loop/test/lagrange/loop/turn_limit_test.exs`, with a scripted agent executable that sleeps or writes on a timer; red while `collect/5` waits forever. Then add the deadline pair by design D3. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/turn_limit_test.exs`. {tokens: 40000} {tier: standard}
  Fault-injection plan: reset the lifetime on each line too; S4 never ends.
  Oracle: the agent's OS process is gone (`kill -0` fails) after the turn returns.
- [x] 3.2 Write `coding-loop/FR-296/S3` first in `answer_queue_test.exs`; red while a resume starts at 0. Then add the resumed spend by design D5. Verify as in 1.1. {tokens: 20000}
  Fault-injection plan: seed `spent` but not `peak`; S3 fails on the peak.
  Oracle: the run's `turn` event after the resume.
  Verify: session_spend_test.exs holds the tests, as it holds the other spend scenarios; `mix test` of it: 10 passed on 2026-12-24.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the resumed session started with `peak: 0` in place of the recorded peak.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs -- a resumed session whose calls stay under its old peak keeps that peak
- [ ] 3.3 Write `coding-loop/FR-296/S1` first in `packages/lagrange_loop/test/lagrange/loop/simulation_test.exs` with the `kill_unit` fault kind of design D4; red until the requeue is in the reap pass of `coding-loop/FR-381`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 30000} {tier: standard}
  Fault-injection plan: fault the answered run instead of requeueing it; S1 fails on R's state.
  Oracle: `World.check!/2` after every tick.
  Built, open on SCR-006 for the words of S1: `mix test` of watch_reap_test.exs: 6 passed on 2026-12-24.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/reap.ex -- `deliver_again?/2` never true, so the reap closes the decision as before.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_reap_test.exs -- an answer whose process died is delivered once more, then asked again

## 4. The same-ask hold

- [x] 4.1 Write `coding-loop/FR-297/S1` first in `packages/lagrange_loop/test/lagrange/loop/same_ask_test.exs`; red while the open alert blocks the hold. Then change `Spend.same/5` by design D6. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/same_ask_test.exs`. {tokens: 20000}
  Fault-injection plan: place the hold on every tick regardless of the lift; the existing one-alert test of the same file fails.
  Oracle: the `Item` count for the key stays 1.
  Verify: `mix test` of same_ask_test.exs with session_spend_test.exs: 13 passed on 2026-12-24.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/spend.ex -- `again?/3` replaced by `true`, so the hold is placed on every tick whatever the lift.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/same_ask_test.exs -- a lifted hold comes back when a fourth run parks on the ask

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `mix openspec.check`. Verify both green.
