## 1. Trim the kernel

- [x] 1.1 Trim `packages/lagrange_kernel/lib/lagrange/accounts/` and `packages/lagrange_kernel/lib/lagrange/accounts.ex` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_kernel` and `mix ops.comment_budget packages/lagrange_kernel/lib/lagrange/accounts packages/lagrange_kernel/lib/lagrange/accounts.ex` exit 0 and `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 50000}
  - Result: same_code (lane base 10bf76eaa) exit 0, comment_budget exit 0, compile --warnings-as-errors exit 0; 11 files, 90 comment and moduledoc lines removed, 8 rewritten (OrganizationCreation moduledoc lost two rationale sentences).
- [x] 1.2 Trim the rest of `packages/lagrange_kernel/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_kernel` and `mix ops.comment_budget packages/lagrange_kernel/lib` exit 0 and `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}
  - Result: same_code exit 0, comment_budget over the kernel's lib exit 0, compile exit 0; 16 files, 50 lines removed, 11 rewritten; TenantWorker moduledoc 43 to 40 lines, the migration classifier's warning to one 3-line block.

## 2. Trim the loop

- [x] 2.1 Trim `packages/lagrange_loop/lib/lagrange/loop/config.ex` and `packages/lagrange_loop/lib/mix/` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_loop` and `mix ops.comment_budget packages/lagrange_loop/lib/lagrange/loop/config.ex packages/lagrange_loop/lib/mix` exit 0 and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 30000}
  - Result: same_code exit 0, comment_budget exit 0, compile exit 0; Config moduledoc 104 to 38 lines (a key list pointing to the default attributes), the lagrange.loop task moduledoc 150 to 128 lines with its usage kept; 229 lines removed, 142 rewritten.
- [x] 2.2 Trim the rest of `packages/lagrange_loop/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/lagrange_loop` and `mix ops.comment_budget packages/lagrange_loop/lib` exit 0 and `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}
  - Result: same_code exit 0, comment_budget over the loop's lib exit 0, compile exit 0; 11 files, 26 lines removed, 22 rewritten (design-decision references outside moduledoc first sentences).

## 3. Suites

- [x] 3.1 Run the package suites: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test`, `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`. Verify each passes. {no-behavior: suites run} {tokens: 10000}
  - Result: kernel 1107 passed; loop 972/977, the 5 failures are the base's `unknown application: :lagrange_loop` in RehearsalOnceTest and RehearsalSandboxTest.

## 4. Gates

- [x] 4.1 Run `mix gatehouse.openspec.task_commit trim-the-narrative-from-the-kernel-and-the-loop --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
  - Result: proposal_checks and tree_guards run first; the task commit is this one.
