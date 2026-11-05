## 1. Friction ledger

- [ ] 1.1 Write `verification/FR-1106/S1` and `S3` first in `packages/gatehouse/test/gatehouse/friction_test.exs` over a fixture repository with the shipped hooks; S1 is red on `main`, which writes no friction row. Then add `Gatehouse.Friction` and `priv/githooks/friction-record` by design D1 and D2 and call the helper from the `commit-msg` hook's refusal path. Verify S1, S3 and the existing `commit_msg_text_test.exs`. Oracle: a row that stores the refusal's text passes S1's row count and fails its no-subject assertion; a helper run under `set -e` that exits on a failed write passes S1 and fails S3.
- [ ] 1.2 Write `verification/FR-1106/S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/friction_record_test.exs`; red on `main`. Then record the refusals of `approve`, `status`, `ids` and the plugin's `precommit.sh` through `Gatehouse.Friction.record/3`. Verify S2 and the existing `approve_test.exs`, `status` and `ids` tests. Oracle: recording only `approve` passes S2, so the test also triggers one `status` and one `ids` refusal and counts three rows.

## 2. Report

- [ ] 2.1 Write `verification/FR-1107/S1` to `S3` first in `packages/gatehouse/test/gatehouse/friction_report_test.exs` over fixture ledgers and session files the test writes, never copied from a real session; red on `main`, where `--friction` is not an option. Then add the `--friction` mode to `Gatehouse.Report` and `mix gatehouse.report`, and `priv/harness_refusals.tsv`, by design D3. Verify S1 to S3 and the existing `report_test.exs`. Oracle: counting repeats as rows with the same key passes S1's count and fails its repeat of 1; a window on the file's modification time passes S1 and fails S2; printing only patterns with a match passes S3's 2 and 1 and fails its zeros.
- [ ] 2.2 Add to `lagrange-orchestrator` the start-of-orchestration step of design D4 and raise the skill's version. Verify the skill's existing tests and `mix docs.rules`.
  {no-behavior: skill text}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate count-every-refusal-an-agent-meets --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
