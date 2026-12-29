# Tasks

Owner decision 2026-12-18 (lane lgrelax-1218): hygiene stops refusing work; real-harm guards stay hard. See proposal.md for the inventory.

## 1. Commit-message style warns (`gates/FR-1994`, `verification/FR-1106`)

- [x] 1.1 The `commit-msg` hook prints each style finding as `commit-msg  warning:` with its fix line and refuses only an empty subject, the Cyrillic rule and a hand-written `Approved-By:`. Verify `gates/FR-1994/S1`, `S2` and `verification/FR-1106/S1`: `packages/gatehouse/test/gatehouse/commit_msg_repair_test.exs` and `friction_test.exs` green. {tier: standard}
  Fault-injection: packages/gatehouse/priv/githooks/commit-msg:62 -- the base hook, `say` (a refusal) for each style finding
  Caught-by: packages/gatehouse/test/gatehouse/commit_msg_repair_test.exs:188 -- each style finding commits with exit 0 and a warning

## 2. Pre-commit (`gates/FR-1995`, `gates/FR-1996`, `gates/FR-1997`)

- [x] 2.1 A partly staged, unformatted input has its staged copy formatted in the index; the working copy is untouched; `pre_commit.partly_staged` is gone from `refusal_fixes.tsv`. Verify `gates/FR-1995/S1`: `githooks_pre_commit_test.exs` green. {tier: standard}
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit:74 -- the base hook, the refusal naming `mix format FILE && git add FILE`
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs:99 -- the commit is made with the staged copy formatted and the edit kept
- [x] 2.2 With `GATEHOUSE_PERSON_TASK` set, the lane guards run with `GATEHOUSE_ACTOR=orchestrator`. Verify `gates/FR-1996/S1`. {tier: standard}
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit:293 -- the base hook, the guards under the caller's actor
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs:707 -- the guard step saw `orchestrator`
- [x] 2.3 A held build lock prints a status line each bound and refuses after six. Verify `gates/FR-1997/S1` and `testing/FR-2142/S1` to `S3`. {tier: standard}
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit:236 -- the base hook, the step ended at the first bound
  Caught-by: packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs:635 -- the status line names the holder and the refusal says 6 s

## 3. The plugin's commit hook (`testing/FR-1033`)

- [x] 3.1 A red parent and an inconclusive parent's failing check warn and the commit goes on; `LAGRANGE_ORCHESTRATOR=1` runs the guards as the orchestrator. Verify `testing/FR-1033/S2`, `S3`: `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs` green. {tier: standard}
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:83 -- the base hook, `return 2` on a red parent
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs:198 -- the commit over a red verdict exits 0 with the warning

## 4. Branch push (`gates/FR-1998`)

- [x] 4.1 A branch push prints `mix openspec.check`'s findings and exits 0; a draft head is still refused; the retry is gone. Verify `gates/FR-1998/S1`, `S2`: `ops/test/pre_push_hook_test.exs` and `packages/gatehouse/test/gatehouse/githooks_pre_push_tree_test.exs` green. {tier: standard}
  Fault-injection: packages/gatehouse/priv/githooks/pre-push:95 -- the base hook, the retry and `exit "$code"`
  Caught-by: ops/test/pre_push_hook_test.exs:58 -- a feature push with a failing check exits 0 after one run

## 5. Gates

- [x] 5.1 Run `mix openspec.check` and the lane's precommit on a gate seat. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
