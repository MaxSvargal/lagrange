## 1. The prompt (target: 0 asks from a blocked note that names a queued gate, an unseen test result or a declared test edit)

- [x] 1.1 Write `coding-loop/FR-777/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`, with the strings of design D1 and the guards of the prompt-regression test plan. S1 is red on the base. Then replace the sentence at `prompt.ex:18` to `:20` with the four sentences of D1 and regenerate `test/fixtures/loop/prompts/coder_system.txt`. Write the same four sentences into the loop branch of `lagrange-lane-protocol` and pin sentence 4 in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_protocol_blocked_test.exs`. Verify S1, S2 and `coding-loop/FR-483/S1`, `S2`, `coding-loop/FR-480/S1`. Oracle: the old sentence left beside the new text fails S1's refute. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the old sentence "set `blocked` to that blocker" left beside the new text (the task oracle; planned, not run on 130 under the load rule)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs:226 -- "the system prompt names the kinds of blocker and what is never one" (refute "set `blocked` to that blocker")

## 2. The schema (target: every new blocked note carries a kind)

- [x] 2.1 Write `coding-loop/FR-778/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs`, S2 replaying a recorded turn whose note holds a string `blocked`. S1 is red on the base. Then change `@note_schema` and `Runner.blocked/1` (design D2). Verify S1, S2 and the stopped-short scenarios of `coding-loop/FR-377`. Oracle: a reader that drops a string `blocked` fails S2. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex -- read/1 returns nil for a string `blocked` (the task oracle; planned, not run on 130 under the load rule)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs:43 -- "a string blocked from an older session parks as today, kind unclassified"

## 3. Routes (target: 0 asks for a wait on a task or change; one figure per kind per day)

- [x] 3.1 Write `coding-loop/FR-779/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs`, with a scripted coder and a fixture base that gains change `x`'s archive commit. All are red on the base, which parks every note. Then add the routes of design D3, the `change:NAME` hold, `blocked_kind` and the `blocked` day figure. Verify S1 to S4. Oracle: a route that reads the kind from `text` instead of `kind` fails S3's variant whose text says "waits". {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex -- hold/1 reads the kind from words of `text` ("waits") instead of `kind` (the task oracle; planned, not run on 130 under the load rule)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs:178 -- "the route reads the kind, not words of the text"

## 4. A note that is not a blocker (target: 0 blocked asks with no evidence)

- [x] 4.1 Write `coding-loop/FR-780/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/blocked_check_test.exs`, with a scripted coder that returns the same note twice and a change whose `tasks.md` names `test/a_test.exs`. All are red on the base. Then add the checks of design D4 before the route. Verify S1 to S4. Oracle: a check that resumes more than once fails S1. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- blocked_resume/6 resumes again when a[:blocked_rule] is already set (the task oracle; planned, not run on 130 under the load rule)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/blocked_check_test.exs:26 -- "a note with no evidence resumes once, then parks quoting the rule"

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate tell-the-coder-what-is-not-a-blocker --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
