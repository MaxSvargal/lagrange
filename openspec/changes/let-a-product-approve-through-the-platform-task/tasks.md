## 1. The tests folder

- [x] 1.1 Write `verification/FR-1114/S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs` over a fixture tree, with a `ProposedContract.change_findings/3` assertion beside it; red on `main`, which approves the draft. Then add the missing-test and empty-folder findings by design D2. Verify S2 and the existing proposed-contract tests. Fault-injection plan: check only that the folder exists; S2's missing file passes the check and the test fails. Oracle: a finding that names the folder but not the file passes a test asserting only refusal, so S2 asserts the reason names `contract/a_test.exs`. {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/proposed_contract.ex -- check only that the folder exists, not the file the contract names
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- verification/FR-1114/S2 a named test the folder lacks refuses its change
- [ ] 1.2 Write `verification/FR-1114/S1`, `S3` and `S4` first in the same file; S1 is red on `main`, which leaves `proposed/contract/` behind. Then move the folder by design D1, with `git mv` for tracked files. Verify S1, S3, S4 and `verification/FR-1008/S4`. Fault-injection plan: rename only the contract file; S1's assertion on `contract/a_test.exs` fails. Oracle: moving the whole `proposed/` folder passes S1 and fails S4, which asserts `proposed/notes.md` stays. {tier: standard}

## 2. Autonomy

- [x] 2.1 Write `verification/FR-1115/S1` and `S2` first in the same file; S1 is red on `main`. Then add `autonomy:` to `Gatehouse.OpenSpec.Escalation.reasons/3` by design D3. Verify S1, S2 and `verification/FR-1008/S6`. Fault-injection plan: match only `human`; the `human-authored` fixture of S1 is approved and the test fails. Oracle: refusing every non-`unattended` value passes S1's refusal and fails its attended draft's approval.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex -- match only `human`, not `human-authored`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- verification/FR-1115/S1 the orchestrator approves the attended draft and leaves the person's

## 3. Already approved

- [x] 3.1 After `remove-the-places-agents-get-stuck` 3.3 lands, write `verification/FR-1116/S1` and `S2` first in the same file, replacing the test "an approved change with no proposed contract has nothing to commit"; S1 is red on `main`, which exits 0. Then refuse a non-draft without `--reapprove` by design D4. Verify S1, S2, `verification/FR-1103/S1` to `S3` and `verification/FR-1008/S1` to `S6`. Fault-injection plan: return the refusal but keep the change in `approved:`; S1's exit assertion fails. Oracle: refusing every approved change also under `--reapprove` passes S1 and S2, so 4.1's S1, which re-approves an approved change, runs in the same suite and fails it.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- drop the approve.nothing_waits refusal from `refused:`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- verification/FR-1116/S1 an approved change is refused when nothing waits
- [x] 3.2 Add a Breaking entry to `packages/gatehouse_openspec/CHANGELOG.md` naming the exit status change and the migration (read the status first, or pass `--reapprove`), and update the approval task's moduledoc. Verify `mix gatehouse.step package_surface` passes. {no-behavior: changelog and doc text; no logic}

## 4. Late contract tests

- [x] 4.1 After 3.1, write `verification/FR-1117/S1` to `S3` first in the same file; S1 is red with 3.1 alone, which refuses an approved change with no proposed contract waiting. Then move the files of the proposed tests folder under `--reapprove` by design D5. Verify S1 to S3. Fault-injection plan: move without the named check; S2's `c_test.exs` moves and the test fails. Oracle: writing the status back to `approved` explicitly passes S1; a version that sets `in-progress` fails S1's status assertion, so S1 asserts the status byte for byte. {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex -- move a late test without the check that the contract names it
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- verification/FR-1117/S2 a late test no contract names moves nothing
- [ ] 4.2 State in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/references/handback.md` where an agent writes a contract test after approval and that the hand-back names `--reapprove` for the orchestrator, by design D5; mirror it in `docs/agents/gates.md`. Verify `mix gatehouse.step prompt_names` and `mix docs.rules` report nothing new. {no-behavior: skill and doc text; no logic} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate let-a-product-approve-through-the-platform-task --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
