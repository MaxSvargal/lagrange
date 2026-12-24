## 1. The section and the queue (`coding-loop/FR-955`)

- [x] 1.1 Write `coding-loop/FR-955/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_from_handback_test.exs` (`async: true`, a fixture repository with a bare remote and record files); all three are red on the base, which has no `--from-handback`. Then add the `landing` section and the four note kinds to `Gatehouse.LaneReport` and the option to the enqueue task (design D1, D2). Verify S1 to S3 and `lane_report_test.exs`. Fault-injection: trust the record's tip without reading the remote; S3 must queue and fail. Second: queue a `failed` record when its tip is pushed; S2 must queue and fail. {tokens: 35000}
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs `land_from_handback_test.exs` and `lane_report_test.exs`.
  Fault-injection: planned as written (trust the record tip; queue a failed record), not run.
  Caught-by: S3 and S2 of `land_from_handback_test.exs`, expected.

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} After 1.1 is on main and lanes use it, compare three days of queue entries with their lanes' records; record the count of entries queued by hand from a filled record with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence. Verify the count is 0 (proposal.md, Metric). {tokens: 8000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate carry-a-lanes-landing-fields-in-its-hand-back-record --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
