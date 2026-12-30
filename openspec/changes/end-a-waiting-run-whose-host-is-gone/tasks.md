## 1. Name the rule

- [x] 1.1 {no-behavior: a spec delta and test tags; the code is on `main`} Tag the tests of `coding-loop/FR-12424/S1` to `S3` in `packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs`. {tokens: 5000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/free_a_waiting_run_whose_host_is_gone_test.exs` is green.
