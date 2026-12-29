## 1. The section and the queue (`coding-loop/FR-955`)

- [x] 1.1 Write `coding-loop/FR-955/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_from_handback_test.exs` (`async: true`, a fixture repository with a bare remote and record files); all three are red on the base, which has no `--from-handback`. Then add the `landing` section and the four note kinds to `Gatehouse.LaneReport` and the option to the enqueue task (design D1, D2). Verify S1 to S3 and `lane_report_test.exs`. Fault-injection: trust the record's tip without reading the remote; S3 must queue and fail. Second: queue a `failed` record when its tip is pushed; S2 must queue and fail. {tokens: 35000}
  Verified: `land_from_handback_test.exs` 3 passed and `lane_report_test.exs` 4 passed on 2026-12-29.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:156 -- `pushed/4` trusted the record's tip in place of the remote's
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_from_handback_test.exs:86 -- "an unpushed tip is refused" (coding-loop/FR-955/S3), the entry was queued with exit 0
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:131 -- `done/2` took a `failed` record as well as a `done` one
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_from_handback_test.exs:75 -- "a failed lane is refused" (coding-loop/FR-955/S2), the entry was queued with exit 0

## 2. Measure

- [x] 2.1 {no-behavior: measurement} After 1.1 is on main and lanes use it, compare three days of queue entries with their lanes' records; record the count of entries queued by hand from a filled record with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence. Verify the count is 0 (proposal.md, Metric). {tokens: 8000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate carry-a-lanes-landing-fields-in-its-hand-back-record --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
