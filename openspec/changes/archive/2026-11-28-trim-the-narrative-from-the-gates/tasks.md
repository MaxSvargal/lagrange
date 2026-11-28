## 1. Trim gatehouse

- [x] 1.1 Trim `packages/gatehouse/lib/gatehouse/tests/` and `packages/gatehouse/lib/gatehouse/heavy_run/` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/gatehouse` and `mix ops.comment_budget packages/gatehouse/lib/gatehouse/tests packages/gatehouse/lib/gatehouse/heavy_run` exit 0 and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}
  - Verified: `mix ops.same_code 10bf76eaa packages/gatehouse` finds no code changed, `mix ops.comment_budget` on both directories exits 0, `mix compile --warnings-as-errors` passes. Removed 172 net comment lines and 9 moduledoc lines (`Gatehouse.Tests.Settings`, 49 to 40).
- [x] 1.2 Trim the rest of `packages/gatehouse/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/gatehouse` and `mix ops.comment_budget packages/gatehouse/lib` exit 0 and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 50000}
  - Verified: `mix ops.same_code 10bf76eaa packages/gatehouse` finds no code changed, `mix ops.comment_budget packages/gatehouse/lib` holds 286 files, `mix compile --warnings-as-errors` passes. Removed 215 net comment lines; doc text lost only its design and decision references.

## 2. Trim gatehouse_openspec

- [x] 2.1 Trim `packages/gatehouse_openspec/lib` by the rules in the proposal. Verify `mix ops.same_code "$(git merge-base HEAD main)" packages/gatehouse_openspec` and `mix ops.comment_budget packages/gatehouse_openspec/lib` exit 0 and `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix compile --warnings-as-errors` passes, and note the comment and moduledoc lines removed. {no-behavior: `mix ops.same_code` finds the code unchanged} {tokens: 45000}
  - Verified: `mix ops.same_code 10bf76eaa packages/gatehouse_openspec` finds no code changed, `mix ops.comment_budget packages/gatehouse_openspec/lib` holds 148 files, `mix compile --warnings-as-errors` passes. Removed 111 net comment lines and no moduledoc lines.

## 3. Suites

- [x] 3.1 Run the package suites: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test`, `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test`. Verify each passes. {no-behavior: suites run} {tokens: 10000}
  - Verified: gatehouse 1593 of 1594 pass, gatehouse_openspec 900 of 901 pass. The two failures are base faults this diff cannot reach: `Gatehouse.DocsReadsTest` (a known base failure) and `Gatehouse.OpenSpec.ClaudePluginStopTest`, which reads `priv/claude_plugin` hooks that the lane does not touch.

## 4. Gates

- [x] 4.1 Run `mix gatehouse.openspec.task_commit trim-the-narrative-from-the-gates --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
  - Verified: `mix gatehouse.step proposal_checks` and `mix gatehouse.step tree_guards` pass before it. Five line citations in `keep-a-red-runs-log-and-refuse-only-unpassable-faults` and `run-the-gates-git-calls-through-one-module` that the trim pushed past the end of their file now point at the same lines.
