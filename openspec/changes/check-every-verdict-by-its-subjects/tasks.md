## 1. The shared subject check (`coding-loop/FR-2182`)

- [x] 1.1 {tier: standard} {tokens: 40000} Write `coding-loop/FR-2182/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/turn/subjects_test.exs`. Then add `Lagrange.Loop.Turn.Subjects` (`prompt/1`, `schema/1` merging `answers` into a kind's schema, `check/3` returning findings and `extra_answer` events), add the optional `subjects/2` callback to `packages/lagrange_loop/lib/lagrange/loop/turn.ex`, and run the check in `Turn.run/4` before the kind's `check/2`, turning `pass` with a finding into `block`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/subjects.ex -- only answered subjects iterated, so an unanswered one yields no finding.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn/subjects_test.exs -- `coding-loop/FR-2182/S1` (verdict stays `pass`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/subjects.ex -- evidence checked for file existence but not for the line.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn/subjects_test.exs -- `coding-loop/FR-2182/S2` (no finding for line 999).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/subjects.ex -- an extra answer counted as a finding.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn/subjects_test.exs -- `coding-loop/FR-2182/S3` (finding for `zz`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/turn/subjects_test.exs` green.

## 2. The access checklist on it (`coding-loop/FR-2183`)

- [ ] 2.1 {tier: deep} {tokens: 40000} Write `coding-loop/FR-2183/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/review_subjects_test.exs`. Then declare the review kind's `subjects/2` from the access subject listing of `coding-loop/FR-1630`, as class `access`. Remove the `checklist` schema property and its own missing-answer rule, and keep `checklist` in the `reviewed` event. Keep the `FR-1630` scenarios in `packages/lagrange_loop/test/lagrange/loop/` green, unchanged.
  Blocked: waits for `check-access-in-every-review-and-task-record`, which builds the access subject listing of `coding-loop/FR-1630` (SCR-001).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/review.ex -- `missing` left out of the class's blocking answers.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_subjects_test.exs -- `coding-loop/FR-2183/S1` (the change archives).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn/review.ex -- the old `checklist` property kept beside `answers`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_subjects_test.exs -- `coding-loop/FR-2183/S2` (two subject fields).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/review_subjects_test.exs test/lagrange/loop/reviewer_turn_test.exs` green.
- [x] 2.2 {no-behavior: docs text} {tier: mechanical} {tokens: 6000} Document subject classes and the `answers` property in `packages/lagrange_loop/usage-rules/`.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate check-every-verdict-by-its-subjects --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
