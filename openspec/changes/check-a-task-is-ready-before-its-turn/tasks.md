## 1. SCR readiness (`verification/FR-9148`, `coding-loop/FR-2173`)

- [ ] 1.1 {tier: standard} {tokens: 25000} Write `verification/FR-9148/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/scr_ready_test.exs`; then add `tasks/2` (`Covers:`, `Tasks:` and the product's `scr: [task_headers:]` headers read from the gatehouse config, ranges across groups, open-status rule) to `packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex` and the `:scr` error and `:scr_unread` warning to `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex -- a range read only within its own group.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scr_ready_test.exs -- `verification/FR-9148/S1` (no error for 3.4).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex -- accepted SCRs counted as open.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scr_ready_test.exs -- `verification/FR-9148/S2` (an error reported).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/scr_ready_test.exs` green.
- [ ] 1.2 {tier: standard} {tokens: 15000} Write `coding-loop/FR-2173/S1` first in `packages/lagrange_loop/test/lagrange/loop/tasks_scr_test.exs`; then add `:scr` to the kinds `Tasks.pick/3` skips in `packages/lagrange_loop/lib/lagrange/loop/tasks.ex` and hold the later open tasks of its group.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- `:scr` left out of the skipped kinds.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tasks_scr_test.exs -- `coding-loop/FR-2173/S1` (2.1 picked).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tasks_scr_test.exs` green.

## 2. Landed work (`coding-loop/FR-2174`)

- [ ] 2.1 {tier: deep} {tokens: 45000} Write `coding-loop/FR-2174/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/verify_turn_test.exs` with a stubbed agent; then report `landed-open:` for open tasks of approved changes in `packages/lagrange_loop/lib/lagrange/loop/health_pass/landed_draft.ex`, add the verify prompt to `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, and in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` launch a `verify` turn on the `mechanical` entry for a landed task with a fault plan, check its edit (only `tasks.md`, only that task), and record `verify_failed` and return the task to its tier on a red test, a surviving fault or a discarded edit, at most once per task.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the landed task launched on its own tier.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verify_turn_test.exs -- `coding-loop/FR-2174/S1` (a `standard` coder turn ran).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a surviving fault ticked.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verify_turn_test.exs -- `coding-loop/FR-2174/S2` (no `verify_failed`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/verify_turn_test.exs test/lagrange/loop/health_pass_landed_draft_test.exs` green.

## 3. Triage (`coding-loop/FR-2175`)

- [ ] 3.1 {tier: deep} {tokens: 45000} Write `coding-loop/FR-2175/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/triage_turn_test.exs` with a stubbed agent; then add the triage prompt (search the base for a counterexample to each cited rule-like decision) to `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, the `triage:` setting to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` run one triage turn on the scout entry before the first coder turn of a `standard`/`deep` task outside `critical` changes and guarded paths, park on a `blocked` answer whose `path:line` exists on the base, together with the change's open tasks citing the same decision, treat any other answer or failure as `ready`, triage once per base commit, and count tokens under `triage`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- a `blocked` answer without a `path:line` parks the task.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/triage_turn_test.exs -- `coding-loop/FR-2175/S2` (no coder turn).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- triage run for `critical` changes.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/triage_turn_test.exs -- `coding-loop/FR-2175/S3` (a triage turn ran).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/triage_turn_test.exs` green.

## 4. Deferred claim (`coding-loop/FR-2176`)

- [ ] 4.1 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2176/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/change_claim_test.exs`; then in `packages/gatehouse_openspec/lib/gatehouse/open_spec/change_claim.ex` return a deferred claim instead of `no claim taken: remote did not answer`, record `claim_deferred`, and take the claim in the lane push in `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/change_claim.ex -- another holder's answer treated as deferred.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/change_claim_test.exs -- `coding-loop/FR-2176/S2` (commit made).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/change_claim_test.exs` green.

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate check-a-task-is-ready-before-its-turn --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
