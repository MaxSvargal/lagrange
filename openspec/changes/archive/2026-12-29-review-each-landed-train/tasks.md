## 1. Review of landed trains (`coding-loop/FR-12247`)

- [x] 1.1 Write `coding-loop/FR-12247/S1` in `packages/lagrange_loop/test/lagrange/loop/train_review_test.exs`, then add `Lagrange.Loop.TrainReview`, its watch step and `mix lagrange.loop review --train`, and route its blocking findings through `Lagrange.Loop.MainRepair.start/3` and the inbox. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_review_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train_review.ex -- `settle/4` does not move the mark; no area counts as guarded; a blocking finding is only recorded
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "a hand landing is reviewed once and its blocking findings end as a fix run and an item"
- [x] 1.2 Read the blast radius of a change the root checkout does not hold from the run's worktree in `Lagrange.Loop.Runner`. {tokens: 5000} {tier: standard}
  Verify: the same test asserts the fix run's task at radius critical.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the radius map reads the root checkout for every change
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "a hand landing is reviewed once and its blocking findings end as a fix run and an item"
- [x] 1.3 Write `coding-loop/FR-12247/S2`, then leave out the landings a `batch_reviewed` event covers and stop before one a live loop still reviews. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_review_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train_review.ex -- `batches/2` names no covered landing, then no pending one
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "a landing its own batch review covers is left out, and one still under review waits"
- [x] 1.4 Write `coding-loop/FR-12247/S3`, then split a large range by top library directory and leave the `generated:` rows out through `Lagrange.Loop.Finish.left_out/1`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_review_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish.ex -- `left_out/1` drops the `generated:` rows; in `train_review.ex` one part holds any size
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "generated files stay out and a range too large for one session is split by directory"
- [x] 1.5 Write `coding-loop/FR-12247/S4`, then start a review only when `Lagrange.Loop.Room` admits one, and try a range without a verdict twice. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_review_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train_review.ex -- `due/3` skips `Room.check/1`; `@tries` is 99
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "a host with no room starts no review, and a landing of prose needs none"
- [x] 1.6 Write `coding-loop/FR-12247/S5`, then start a review at most once in 24 hours and leave resource snapshots out. {tokens: 8000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_review_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train_review.ex -- `daily/2` never waits; the snapshots glob is gone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "the landings of a day get one review"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate review-each-landed-train --strict`. Verify each exits 0. {tokens: 5000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
