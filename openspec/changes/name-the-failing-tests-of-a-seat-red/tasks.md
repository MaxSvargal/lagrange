## 1. The gate's reading

- [x] 1.1 Write `coding-loop/FR-811/S1` and `S2` and `coding-loop/FR-812/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_suite_red_test.exs` with a `# protects:` header, from fixtures cut from the tails of `efca5434-precommit-a7391e4.log` and `8c6f3cf9-precommit-e88d095-3.log` into `packages/lagrange_loop/test/fixtures/loop/gates/`; all four are red on the base, which ends each `environment: :harness`. Then add the suite red and unclean readers to `Gate.unnamed/1` in the order of design D2 and the message of D3. Fault-injection: drop the `fails alone:` branch and S1 ends `:harness` again; read the unclean lines instead of the suite findings and S1 of `FR-812` loses the two test findings. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gate_suite_red_test.exs test/lagrange/loop/gate_unnamed_red_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- drop the `fails alone:` branch; S1 loses the test that printed no block.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_suite_red_test.exs "the fails alone line names two tests" (coding-loop/FR-811/S1)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- read the unclean lines instead of the suite findings; S1 loses the two tests.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_suite_red_test.exs "a suite red with an asset build in the checkout" (coding-loop/FR-812/S1)

## 2. The runner

- [x] 2.1 After 1.1, write `coding-loop/FR-811/S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_suite_red_test.exs` with the stub gate and stub coder of `packages/lagrange_loop/test/lagrange/loop/gate_unnamed_red_test.exs`. It is green once 1.1 lands unless `coding-loop/FR-796` reruns a named red; keep its local rerun to outputs that name nothing. Fault-injection: route every seat red through the `FR-796` local rerun and S3 sees a second gate run before the repair. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gate_suite_red_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- rerun every seat red locally first; S3 sees a second red gate run before the repair.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_suite_red_test.exs "the runner sends a named suite red to the coder" (coding-loop/FR-811/S3)

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate name-the-failing-tests-of-a-seat-red --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: gate}
