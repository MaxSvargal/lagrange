## 1. Record and return

- [ ] 1.1 Write `coding-loop/FR-461/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/answer_record_test.exs` over a fixture repository with a parked run and a fake agent CLI that writes a marker when started; red on the base, which starts it. Then make the default effect of `Decide.decide/4` for a run record only, keep the item open and decided, and print the new lines in `answer/4` and `decide/4` of `Mix.Tasks.Lagrange.Loop` by design D1 and D4. Verify the new test, `decide_test.exs` and the existing `answer` tests. Oracle: a default effect that still calls `Runner.answer/4` starts the marker in S1. {tokens: 40000}

## 2. The watch delivers

- [ ] 2.1 After 1.1, write `coding-loop/FR-462/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/watch_deliver_test.exs` with a fake `systemd-run` that records its arguments and injected limit, load and clock; red on the base, which has no delivery pass. Then add the delivery pass to `Watch.tick/2`, the `deliver` task and the `delivery_started` and `delivery_failed` events by design D2 and D3. Verify the new test, `watch_test.exs` and `runner_answer_test.exs`. Oracle: a pass that ignores the live deliveries starts a third unit in S1; a unit without `--slice` fails S2. {tokens: 60000}

## 3. The batch

- [ ] 3.1 After 1.1, write `coding-loop/FR-463/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/answer_runs_test.exs`; red on the base, where `--runs` is unknown. Then add `--runs` to `answer` and its usage text by design D5. Verify the new test. Oracle: a loop that stops at the first refusal fails S1. {tokens: 20000}

## 4. The skill

- [ ] 4.1 After 1.1, state in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` that `answer` returns at once and that `log RUN` shows the outcome. Verify the skill file tests in `packages/gatehouse_openspec` pass. {no-behavior: skill text, graded by its existing file tests} {tokens: 8000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hand-an-answer-back-to-the-watch --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
