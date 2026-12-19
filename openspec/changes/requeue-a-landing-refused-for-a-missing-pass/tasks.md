# Tasks

Owner order of 2026-12-19 (lane lglandpass-1219); see proposal.md for the evidence.

## 1. Land on a recorded pass, requeue a missing one

- [ ] 1.1 The lander records M of the graded tree as a `precommit` pass in the base checkout's ledger before the push, and a land grade the harness failed requeues. Verify `coding-loop/FR-10308/S1` and `S2`: `mix test test/lagrange/loop/runner_land_push_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex:209 -- recorded no ledger row (`merged == graded -> :ok`); the S1 test's push was refused
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:226 -- the pushed M carries its precommit pass in the base checkout before the push
- [ ] 1.2 A landing push refused only for a missing recorded pass requeues the change, never parks. Verify `coding-loop/FR-10308/S3`: `mix test test/lagrange/loop/runner_land_push_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1720 -- matched no refusal (`@no_pass ~r/no such refusal/`); the S3 test found a `finish_parked`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:246 -- a landing push refused for a missing pass requeues the change, never parks
- [ ] 1.3 The watch's sweep requeues a finish parked on such a refusal, once per change. Verify `coding-loop/FR-10308/S4`: `mix test test/lagrange/loop/harness_verdict_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/harness_verdict.ex:63 -- dropped the `finish:%:land:%` clause of the sweep's filter; the S4 test found the question open
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_verdict_test.exs:204 -- a finish parked on a landing push refused for a missing pass is requeued once
