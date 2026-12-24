## 1. Move without changing

- [ ] 1.1 Record the baseline: run `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` and keep the count of tests, failures and skips. Verify: the counts are written in this task's commit message. {no-behavior: a recorded baseline} {tier: standard}
- [ ] 1.2 Move the outcome classification into `Lagrange.Loop.Runner.Outcome` and the transitions and run events into `Lagrange.Loop.Runner.Transition`, by the proposal. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`: the same counts as 1.1. {tokens: 50000}
  Fault-injection plan: swap the `split` and `stalled` outcomes in `Outcome`; `soft_limit_test.exs` fails.
  Oracle: `git diff --stat main -- packages/lagrange_loop/test` prints nothing.
- [ ] 1.3 Move the coder turn and its repair ladder into `Lagrange.Loop.Runner.Turn`, `answer/4` and its delivery into `Lagrange.Loop.Runner.Answer`, and the base handling into `Lagrange.Loop.Runner.Base`, with delegates on `Runner`. Verify as in 1.2. {tokens: 50000}
  Fault-injection plan: drop the kept-diff restore from `Answer`; `answer_fault_test.exs` fails.
  Oracle: no test file changes, and `mix xref graph --source lib/lagrange/loop/runner/outcome.ex --sink lib/lagrange/loop/runner/turn.ex` finds no path.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify both green. {no-behavior: gate runs} {tier: standard}
