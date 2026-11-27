## 1. Trim the kernel

- [ ] 1.1 Trim `packages/lagrange_kernel/lib/lagrange/accounts/` and `packages/lagrange_kernel/lib/lagrange/accounts.ex` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_kernel` and `mix ops.comment_budget packages/lagrange_kernel/lib/lagrange/accounts packages/lagrange_kernel/lib/lagrange/accounts.ex` exit 0 and `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 50000}
- [ ] 1.2 Trim the rest of `packages/lagrange_kernel/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_kernel` and `mix ops.comment_budget packages/lagrange_kernel/lib` exit 0 and `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}

## 2. Trim the loop

- [ ] 2.1 Trim `packages/lagrange_loop/lib/lagrange/loop/config.ex` and `packages/lagrange_loop/lib/mix/` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_loop` and `mix ops.comment_budget packages/lagrange_loop/lib/lagrange/loop/config.ex packages/lagrange_loop/lib/mix` exit 0 and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 30000}
- [ ] 2.2 Trim the rest of `packages/lagrange_loop/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_loop` and `mix ops.comment_budget packages/lagrange_loop/lib` exit 0 and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}

## 3. Suites

- [ ] 3.1 Run the package suites: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test`, `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`. Verify each passes. {no-behavior: suites run} {tokens: 10000}

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.task_commit trim-the-narrative-from-the-kernel-and-the-loop --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
