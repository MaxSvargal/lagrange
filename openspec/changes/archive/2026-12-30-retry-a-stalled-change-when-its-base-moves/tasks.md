## 1. Groundwork

- [x] 1.1 Make `Refusals.tree/3` and `Git.ancestor?/3` public as `Git.tree/3` and `Git.ancestor?/3` (design D10) and point `Refusals` at them. Verify `watch_refusal_test.exs` passes unchanged. {no-behavior: a move of two private functions} {tokens: 15000}
- [x] 1.2 Write `coding-loop/FR-476/S5` first in `packages/lagrange_loop/test/lagrange/loop/watch_stall_retry_test.exs`; red while `@health` has no `stall_retries`. Then add `stall_retries: 2` and `stall_cooldown_minutes: 30` to `@health` in `Lagrange.Loop.Config`, checked by `health!/1` as whole numbers of 0 or more with no `nil`, and document them in the moduledoc. Verify S5 and `loop_health_test.exs`. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- `stall_retries` is added to the keys that may be `nil`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_retry_test.exs -- S5 "the retry settings are whole numbers of 0 or more"

## 2. Start again on a base move

- [x] 2.1 In the runner's `stall/4`, add `base` (the merge base of the loop's branch and its base ref) and `tree` (the change directory's tree there) to the stall verdict's `data` (design D1). Verify a runner test reads both from the event of a stalled task. {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `base` is the loop's start `commit` instead of the merge base.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_retry_test.exs -- "a stall records the base its branch held and the change's tree there"
- [x] 2.2 After 1.1 and 1.2, write `coding-loop/FR-476/S1` to `S4` first in the same test file; red while `ran/2` keeps every stalled change. Then add `Lagrange.Loop.Stalls` with `held/4` (design D2 to D4, D6), feed it to `ran/2` so a `:moved` head leaves `ran` and resumes from its branch through `resume_from/4`, and record `retry_of` and `retry` on the start event (D5). Verify S1 to S4, `watch_orphan_test.exs`, `watch_refusal_test.exs` and the `coding-loop/FR-015` tests. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stalls.ex -- the ancestry check is dropped (any differing head counts as moved), and then the cool-down is compared with the loop's start time.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_retry_test.exs -- `coding-loop/FR-476/S2` (ancestry) and S3 (cool-down)

## 3. Hand the finding to the retry

- [x] 3.1 After 2.2, write `coding-loop/FR-477/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stall_retry_prompt_test.exs`; red while the launch passes no stall. Then pass `stalled:` from the watch to the launch and add the earlier-stall section to the first turn of the stalled task in `Prompt.first/1` (design D8). Verify S1, S2 and `coder_prompt_test.exs`. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the section is added to every turn of the task, and then to the first turn of every task.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stall_retry_prompt_test.exs -- `coding-loop/FR-477/S1`

## 4. Final stall and wait lines

- [x] 4.1 After 2.2, write `coding-loop/FR-478/S1` to `S4` first in `watch_stall_retry_test.exs`; red while a third identical stall still retries. Then add `Stalls.alert/3` (design D7), called in the tick beside `Refusals.alert/3`, and the run-of-identical-stalls count (D6). Verify S1 to S4. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stalls.ex -- the count includes stalls on other tasks, and then the item is opened with `Inbox.open/2` so `on_wait` never runs.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_retry_test.exs -- `coding-loop/FR-478/S2` (count) and S1, S3 (ask)
- [x] 4.2 After 4.1, write `coding-loop/FR-479/S1` first in the same file; red while the line reads "does not start it again". Then build the three texts in `Stalls` and use them in `decide/2` and `blocker/4` (design D9). Verify S1 and `watch_unit_test.exs`. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the dependant's blocker keeps "ended stalled".
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_stall_retry_test.exs -- `coding-loop/FR-479/S1`

## 5. Gates

- [x] 5.1 Run `mix precommit` and `openspec validate retry-a-stalled-change-when-its-base-moves --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Gate record (2026-12-12, lane lgretry-1212): `lagrange-lane-run lagrange precommit --wait 7000` exit 0, "precommit: green on base main at 9fad4ac14, tree f37943dddb87" on head 9e6b2b7c78; `openspec validate retry-a-stalled-change-when-its-base-moves --strict` valid.
