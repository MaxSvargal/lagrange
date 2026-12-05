## 1. The rate (`verification/FR-1419`)

- [x] 1.1 Write `verification/FR-1419/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/rate_test.exs`, building a temp repository with lane and loop commits carrying `Change:`/`Task:` trailers, an archived change and a revert; red on the base, where no rate exists. Then add the rate over first-parent history (design D1 to D4) and the `gatehouse.openspec.rate` Mix task with `--days` and `--json`. {tokens: 60000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" nice -n 10 mix test test/gatehouse/open_spec/rate_test.exs --max-cases 2` green; S1 to S3 red on the base.
  Fault-injection plan: count only commits whose author is the loop; S1 must fail with 2 for `gates`. Read the stream from open changes only; S2 must fail with `runtime` at 0. Ignore reverts; S3 must fail with 4.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/rate.ex -- ignored the reverts of the window (the S3 fault)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/rate_test.exs -- S3 "a thin stream and a reverted tick" counted 4, not 3

## 2. The outcome record (`coding-loop/FR-938`)

- [x] 2.1 Write `coding-loop/FR-938/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/outcome_figures_test.exs` over the runner's envelope with a temp events file; red on the base, where the `closed` figures drop estimate and size. Then add the four figures to the `closed` envelope (design D5). {tokens: 25000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/outcome_figures_test.exs --max-cases 2` green.
  Fault-injection plan: send the size under `estimate`; S1 must fail on 30000. Write `estimate: 0` for a task with none; S2 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- wrote `estimate: 0` for a task with none
  Caught-by: packages/lagrange_loop/test/lagrange/loop/outcome_figures_test.exs -- S2 "a task with no estimate" read 0, not nil

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate measure-each-streams-delivery-rate-from-every-landed-task --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
