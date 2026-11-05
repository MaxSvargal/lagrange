## 1. Report what did not report

- [ ] 1.1 Write `gates/FR-004/S1` to `S5` first in `ops/test/canary_absent_test.exs`, over a temporary repository with a bare `origin`, push records written by the test, and real child processes for the live and reused-pid cases; S1 and S3 are red where the gate prints only an existing row. Then write the push record from `.githooks/pre-push` (protected: the person approves the hook edit) and from the detached run, and add the three-way report to the gate's canary line by design D1. Verify S1 to S5 and `ops/test/canary_test.exs`. Oracle: the gate's output and its `canary` ledger row equal the scenario's for each record state; a gate that reads only the row prints nothing for S1.
  Fault-injection: the liveness check ignores the start time, and then the gate reports the newest record whether or not it landed.
  Caught-by: `ops/test/canary_absent_test.exs`.
- [ ] 1.2 Write `gates/FR-005/S1` to `S6` first in `ops/test/molecule_full_test.exs`, over a fake tier runner that fails chosen files, a temporary tier store and a clock seam; red where no full run exists. Then add the due rule, the full run after the canary, the contradiction report, the store removal, the prepush lines and `mix lagrange.molecule_full` by design D2. Verify S1 to S6. Oracle: the set of files the fake runner was asked to run equals every Molecule file in S1, S3 and S4 and none after the ninth landing in S3; the store after S1 lacks exactly the contradicted file.
  Fault-injection: the due rule uses the count only, and then a failure with no recorded pass is reported as contradicted.
  Caught-by: `ops/test/molecule_full_test.exs`.
- [ ] 1.3 Measure one full Molecule run on the owner's machine with `/usr/bin/time -l mix lagrange.molecule_full`, record it in this design and `docs/agents/measurements.md` with `MEASURED <date>`, and set the default N so the day's full runs at the day's landing count stay under one hour; update `gates/FR-005/S3` if N moves.
  {no-behavior: measurement only}
- [ ] 1.4 Add the two new prepush lines and `mix lagrange.molecule_full` to `docs/agents/gates.md`.
  {no-behavior: documentation}

## 2. Gates

- [ ] 2.1 Confirm `speed-up-the-dev-loop` has archived and `testing/FR-295` and `testing/FR-1072` still read as this change's Context says. If `split-the-testing-capability` has archived, confirm `gates` exists; otherwise this change creates it. Run `mix gatehouse.openspec.id_next gates --peek` and confirm `gates/FR-004` and `FR-005` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate report-what-the-canary-and-molecule-keys-miss --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
