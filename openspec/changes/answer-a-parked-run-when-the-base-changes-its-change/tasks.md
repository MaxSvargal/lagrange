## 1. The park keeps its base

- [ ] 1.1 Write `coding-loop/FR-798/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs`, over repos built with git in a temp dir; both are red on the base, where `bring_base/4` returns `:ok` silently. Then return `{:current, base}` and `{:skipped, reason}` from `bring_base/4`, record the events, add the prompt line, and record `base_at_park` in `parked_on_base/3` and the waiting verdict. Oracle: a `bring_base/4` that records `base_current` also for a dirty worktree fails S2. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_changed_answer_test.exs` green, S1 red on the base.

## 2. The watch answers

- [ ] 2.1 After 1.1, write `coding-loop/FR-797/S1` to `S3` first in the same file; S1 is red on the base, where the run stays parked. Then add the tick step before the deliveries of `coding-loop/FR-462` in `Lagrange.Loop.Watch`, the `rule:base-changed` decision through `Decide.decide/4`, and `loop: [base_changed_answer:]` in `Lagrange.Loop.Config`. Oracle: a rule that compares the whole tree instead of the change directory fails S2. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/base_changed_answer_test.exs` green.

## 3. Document and record

- [ ] 3.1 Describe the base-changed answer and the three base events in `packages/lagrange_loop/README.md`, and add the 2026-11-23 RESHER figures of design.md, Evidence, to `docs/agents/measurements.md` as `MEASURED 2026-11-23`. Verify: the sections are there. {tokens: 6000} {no-behavior: documentation}
