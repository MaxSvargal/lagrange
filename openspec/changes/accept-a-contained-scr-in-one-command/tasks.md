## 1. The grant rule (`verification/FR-9147`)

- [ ] 1.1 Write `verification/FR-9147/S4` in `packages/gatehouse/test/gatehouse/readonly_approval_commit_test.exs`; then let `Gatehouse.Base` count an `Approval-Rule: grant` commit of a listed author (`verification/FR-9138`) for the paths its `Covers:` names. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/base.ex -- count a grant commit for every path it changed; skip the author check.
  Caught-by: packages/gatehouse/test/gatehouse/readonly_approval_commit_test.exs -- `verification/FR-9147/S4` (`y/contract.yaml` passes).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/readonly_approval_commit_test.exs test/gatehouse/message_check_approved_by_test.exs` green.

## 2. The task (`verification/FR-9147`)

- [ ] 2.1 Write `verification/FR-9147/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse_openspec_scr_accept_test.exs`; then add `mix gatehouse.openspec.scr.accept`, reusing `ScrStatus` for the record and the contract writer of `Gatehouse.OpenSpec.Approve` for the rows, and committing through the path `Gatehouse.Instruct` uses. {after: 1.1} {tokens: 40000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scr_accept.ex -- accept a `cross-capability` SCR; write the SCR record before checking the actor.
  Caught-by: packages/gatehouse_openspec/test/gatehouse_openspec_scr_accept_test.exs -- `verification/FR-9147/S2` (the SCR changed) and `verification/FR-9147/S3` (the file changed).
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse_openspec_scr_accept_test.exs` green.
- [ ] 2.2 {no-behavior: docs} Name the task in the `approved_by_by_hand` fix text's list in `docs/agents/` and in the `lagrange-orchestrator` skill's SCR section. Verify `git grep -n "gatehouse.openspec.scr.accept" -- docs packages/gatehouse_openspec/priv` finds both. {after: 2.1} {tokens: 4000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate accept-a-contained-scr-in-one-command --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
