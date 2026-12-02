## 1. The park keeps its base

- [x] 1.1 Write `coding-loop/FR-798/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs`, over repos built with git in a temp dir; both are red on the base, where `bring_base/4` returns `:ok` silently. Then return `{:current, base}` and `{:skipped, reason}` from `bring_base/4`, record the events, add the prompt line, and record `base_at_park` in `parked_on_base/3` and the waiting verdict. Oracle: a `bring_base/4` that records `base_current` also for a dirty worktree fails S2. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_changed_answer_test.exs` green, S1 red on the base.
  Decision: `bring_base/4` keeps its return values (its callers match `:ok`); the outcome is `base_state/1` (`{:merge, base}`, `{:current, base}` or `{:skipped, reason}`), which `bring_base/5` acts on and the answer's delivery records through `base_noted/4` (`base_current`, `base_skipped`; `base_merged` stays the merge's own) and turns into the line appended to the turn's prompt. A merge the answer hands to the turn as a conflict (`coding-loop/FR-382`) records `base_conflict` and no line. `base_at_park` is added to every waiting verdict in `Runner.record/5`, from the commit `brings` names.
  Not run in this lane (operator mode: no tests, compile over 2 minutes); the orchestrator's end gate runs the Verify line and the fault injections below.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `base_state/1` checks the ancestor before the uncommitted paths, so a dirty worktree records `base_current`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs:146 -- "a dirty worktree is named"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `base_noted/4` records nothing for `{:current, base}`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs:132 -- "an answer over an unchanged base says so"

## 2. The watch answers

- [x] 2.1 After 1.1, write `coding-loop/FR-797/S1` to `S3` first in the same file; S1 is red on the base, where the run stays parked. Then add the tick step before the deliveries of `coding-loop/FR-462` in `Lagrange.Loop.Watch`, the `rule:base-changed` decision through `Decide.decide/4`, and `loop: [base_changed_answer:]` in `Lagrange.Loop.Config`. Oracle: a rule that compares the whole tree instead of the change directory fails S2. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_changed_answer_test.exs` green.
  Decision: the rule is `Lagrange.Loop.BaseChanged.answer/2`, called in the watch's tick after the orphan answers and before `deliveries/3`. It reads the base commit of the run's last waiting verdict (`base_at_park`, else the fork point `base` of `coding-loop/FR-795`), diffs it against the base in `openspec/changes/CHANGE/`, skips a base already in the run's branch, and records a `base_changed` event naming the commit, so a second tick at the same commit answers nothing even before the run parks again. An ask whose item offers fixed options, or one addressed to the person, refuses the rule's decision through `Decide.decide/4` and stays waiting.
  Not run in this lane (operator mode); the orchestrator's end gate runs the Verify line and the fault injections below.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/base_changed.ex -- `changed/3` diffs the whole tree instead of the change directory
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs:97 -- "a base move outside the change answers nothing"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/base_changed.ex -- `answered_at?/2` always false and `parked_at/1` reads the first waiting verdict
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs:108 -- "one answer per base commit"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- no call of `BaseChanged.answer/2` in the tick
  Caught-by: none in this file (it calls the rule directly); the watch's call is one line guarded by `base_changed_answer:`, which the test at :122 reads.

## 3. Document and record

- [ ] 3.1 Describe the base-changed answer and the three base events in `packages/lagrange_loop/README.md`, and add the 2026-11-23 RESHER figures of design.md, Evidence, to `docs/agents/measurements.md` as `MEASURED 2026-11-23`. Verify: the sections are there. {tokens: 6000} {no-behavior: documentation}
