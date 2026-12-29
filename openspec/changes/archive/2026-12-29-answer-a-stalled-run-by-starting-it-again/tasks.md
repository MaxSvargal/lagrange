## 1. Record the answer

- [x] 1.1 Write `coding-loop/FR-2151/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/answer_stalled_test.exs` with the setup of `answer_runs_test.exs`, red on the base, which refuses S1 with "it is stalled". Then let `Decide.locked/3` take a stalled run on its `stalled:` item or a `restart:RUN` hold item (design D1) and print `restart queued` in `answer` and `answer --runs`. Fault-injection plan: accept any stalled run; S3 records on a superseded run. Second: record on a new hold item while a `stalled:` item is open; S1 finds two open items. Oracle: refusing again fails S2 on exit 1. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/answer_stalled_test.exs test/lagrange/loop/answer_runs_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- accepted any stalled run
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_stalled_test.exs -- S3 failed: a superseded run was recorded
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- held a new item while a `stalled:` one was open
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_stalled_test.exs -- S1 failed: two open items

## 2. Restart with the answer first

- [x] 2.1 Write `coding-loop/FR-2152/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_stall_answer_test.exs` with the scripted agent of `watch_stall_retry_test.exs`, red on the base, which starts nothing for S1. Then add the `:answered` case to `Stalls.held/4` (design D2), the answer section to `Prompt.stall/1` (design D3), the count reset in `Stalls.identical/3` (design D4) and the closes of design D5. Fault-injection plan: leave out the count reset; S2 opens a person item. Second: close the item before the loop starts; a failed start loses the answer and S1's restart has no item. Oracle: dropping the answer from the prompt fails S1. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_stall_answer_test.exs test/lagrange/loop/watch_stall_retry_test.exs test/lagrange/loop/stall_retry_prompt_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stalls.ex -- left out the count reset
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_answer_test.exs -- S2 failed: the change was not started
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- dropped the answer from the prompt
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_answer_test.exs -- S1 failed
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stalls.ex -- left a withdrawn change's answer open
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_answer_test.exs -- S3 failed

## 3. Gates

- [x] 3.1 Run `mix openspec.check` and `openspec validate answer-a-stalled-run-by-starting-it-again --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
