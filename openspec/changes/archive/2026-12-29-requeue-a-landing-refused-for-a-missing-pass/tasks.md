# Tasks

Owner order of 2026-12-19 (lane lglandpass-1219); see proposal.md for the evidence.

## 1. Land on a recorded pass, requeue a missing one

- [x] 1.1 The lander records M of the graded tree as a `precommit` pass in the base checkout's ledger before the push, and a land grade the harness failed requeues. Verify `coding-loop/FR-10308/S1` and `S2`: `mix test test/lagrange/loop/runner_land_push_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex:241 -- recorded no ledger row (`merged == graded -> :ok`); the S1 test's push was refused
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:226 -- the pushed M carries its precommit pass in the base checkout before the push
- [x] 1.2 A landing push refused only for a missing recorded pass requeues the change, never parks. Verify `coding-loop/FR-10308/S3`: `mix test test/lagrange/loop/runner_land_push_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1859 -- matched no refusal (`@no_pass ~r/no such refusal/`); the S3 test found a `finish_parked`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:246 -- a landing push refused for a missing pass requeues the change, never parks
- [x] 1.3 The watch's sweep requeues a finish parked on such a refusal, once per change. Verify `coding-loop/FR-10308/S4`: `mix test test/lagrange/loop/harness_verdict_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/harness_verdict.ex:60 -- dropped the `finish:%:land:%` clause of the sweep's filter; the S4 test found the question open
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_verdict_test.exs:220 -- a finish parked on a landing push refused for a missing pass is requeued once
- [x] 1.4 A landing push killed at its time limit requeues the change too: on 2026-12-29 a RESHER push stopped after 120 s in the pre-push queue for a check seat and was reported as a conflict (loop event 458519). Verify `coding-loop/FR-10308/S5`: `mix test test/lagrange/loop/runner_land_push_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1897 -- matched no killed push (`git FAULT`); the S5 test found a `finish_parked`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:263 -- a landing push killed at its time limit requeues the change, never parks
