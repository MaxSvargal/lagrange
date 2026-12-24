## 1. The class

- [ ] 1.1 Write `verification/FR-1167/S1` to `S4` first in `packages/gatehouse/test/gatehouse/lessons_class_test.exs` over a fixture journal; red with no `class_key/1`. Then add `Gatehouse.Lessons.class_key/1` and `class_id/1` by design D1 and the second grouping in `mix lagrange.lessons`. Verify S1 to S4 and `verification/FR-1015/S1` to `S5`. Fault-injection plan: mask every word; S2's two classes get one key. Oracle: masking only `/`-tokens passes S1 for paths and fails a fixture whose signature names a module and a quoted file name. {tier: standard}
  Blocked: waits for `learn-from-each-incident` (`Gatehouse.Lessons`, the journal) to land.

## 2. The record

- [ ] 2.1 Write the parser cases first in `packages/gatehouse/test/gatehouse/failure_record_test.exs` over commit bodies (trailers in two commits, two `Guard` lines, a malformed `Sites`); red with no module. Then add `Gatehouse.FailureRecord.parse/1` by design D2. Verify the cases. Fault-injection plan: read only the last commit; the two-commit case fails. Oracle: splitting the body on blank lines instead of `git interpret-trailers` passes plain bodies and fails a body whose trailer block follows a signed-off line.
- [ ] 2.2 Write `verification/FR-1168/S1` to `S5` first in `packages/gatehouse/test/gatehouse/handback_failure_record_test.exs` over a fixture repository with kept reports (the format of `gates/FR-020`); red with no step. Then add the cleared-class computation of design D3 and the `failure_record` step to `Gatehouse.Handback`, after the whole-tree checks and before the guard proof. Verify S1 to S5 and `testing/FR-1034/S1` to `S3`, `coding-loop/FR-208/S5`. Fault-injection plan: compare against the oldest report instead of the newest; S2 fails for a class cleared in the middle. Oracle: counting trailers passes S2 and passes S3's `3/2`, so S3 asserts the message names the unequal numbers. {tier: standard}
  Blocked: waits for `report-every-failure-in-one-run` (the reports) and `hand-back-a-lane-after-a-trial-merge` to land.

## 3. The guard

- [ ] 3.1 Write `verification/FR-1169/S1` to `S5` first in the same file; then add the `Guard`/`No-guard` checks (existence, touched by the lane, kind, the `# guards:` line, SCR path, 40 characters) and the ceiling-row refusal. Verify S1 to S5. Fault-injection plan: accept any existing path; S2 fails. Oracle: checking existence on the base tree passes a guard the lane added (absent at the base), so S2 puts the guard only in the merged tree and the rule in an untouched file.
- [ ] 3.2 Write `verification/FR-1170/S1` to `S4` first in `packages/gatehouse/test/gatehouse/handback_guard_proof_test.exs` with a fixture lane (a fixed migration and a new rule); then add the reverted copy and the three guard runners of design D4, and the `unproven` path. Verify S1 to S4. Fault-injection plan: revert the guard's own files with the fix; the rule is gone, the run passes by absence, and S1 fails. Oracle: a guard that fails because the reverted copy does not compile passes a bare "it failed" assertion, so S1 asserts the failure names the class's file.

## 4. The measure

- [ ] 4.1 Write `verification/FR-1171/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_classes_test.exs` over a fixture history and journal; red with no section. Then add the section to `Gatehouse.OpenSpec.Metrics` by design D5 and its target row (0 recurrences) in the targets file. Verify S1 to S3 and `verification/FR-1133` scenarios. Fault-injection plan: compare journal rows to the class's first sighting instead of its record's commit; S1 reports a row that came before the guard. Oracle: counting the journal rows of the class passes a fixture with one row and fails S1's, which has a row before the commit and one after. {tier: standard}
  Blocked: waits for `report-cost-speed-and-quality-each-week` to land.

## 5. The lane's habit

- [ ] 5.1 Add one paragraph to the `lagrange-lane-protocol` and `lagrange-orchestrator` skills: when a gate failure is cleared, find every site of the class (`Swept:`), fix all of them, add or extend the guard, and put the five trailers in the fix commit; give the shape. Verify `packages/gatehouse_openspec/test/claude_plugin_test.exs` and `prompt_names`. Fault-injection plan: name `Failure-class` in the skill but not `Sites`; a test that greps the skill for all five trailer names fails. Oracle: a sentence that says "add a guard" without the shape passes a grep for "guard" and fails the five-name test. {no-behavior: skill text; the hand-back grades the shape} {tier: standard}
- [ ] 5.2 Add one paragraph to `docs/agents/gates.md` on the record, the guard proof and the metric; run `mix precommit`. Verify its docs steps pass. {no-behavior: a document} {tier: standard}

## 6. Gates

- [ ] 6.1 After the first landed records, read the kept reports and the records and write the classes cleared per week, the share with a guard, the unproven count and the rounds per class as `MEASURED` rows in `docs/agents/measurements.md`. Verify the rows carry date, host and head. {no-behavior: a measurement} {tier: standard}
- [ ] 6.2 Run `mix precommit`, `mix openspec.check` and `openspec validate turn-each-fixed-failure-into-a-guard --strict`; verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
