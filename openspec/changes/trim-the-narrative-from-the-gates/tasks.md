## 1. Trim gatehouse

- [ ] 1.1 Trim `packages/gatehouse/lib/gatehouse/tests/` and `packages/gatehouse/lib/gatehouse/heavy_run/` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/gatehouse` and `mix ops.comment_budget packages/gatehouse/lib/gatehouse/tests packages/gatehouse/lib/gatehouse/heavy_run` exit 0 and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}
- [ ] 1.2 Trim the rest of `packages/gatehouse/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/gatehouse` and `mix ops.comment_budget packages/gatehouse/lib` exit 0 and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 50000}

## 2. Trim gatehouse_openspec

- [ ] 2.1 Trim `packages/gatehouse_openspec/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/gatehouse_openspec` and `mix ops.comment_budget packages/gatehouse_openspec/lib` exit 0 and `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}

## 3. Suites

- [ ] 3.1 Run the package suites: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test`, `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test`. Verify each passes. {no-behavior: suites run} {tokens: 10000}

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.task_commit trim-the-narrative-from-the-gates --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
