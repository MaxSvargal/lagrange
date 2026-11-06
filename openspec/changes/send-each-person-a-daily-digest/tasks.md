## 1. Digest

- [ ] 1.1 Write `coding-loop/FR-178/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/digest_test.exs` over fixture run events and a fixture repository; red with no `Lagrange.Loop.Digest`. Then add `Digest.build/3` by design D1 and D2, the `digest` subcommand with `--person`, `--since` and `--json`, and its MCP tool. Verify S1 to S3 and the existing report tests. Fault-injection plan: compute the landed spend separately from `report`; S2's equality fails on a parked change's repair turns. Oracle: a digest that ignores the person filter passes S2 and S3 and fails S1.

## 2. Schedule

- [ ] 2.1 Write `coding-loop/FR-179/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/digest_schedule_test.exs` with a fixed clock and a recording `on_digest`; red with no daily step. Then add `loop: [digest: [at:, persons:]]`, `on_digest:` and the watch's step by design D3 and D4, with the sent marker as a run event. Verify S1 to S4. Fault-injection plan: keep the sent marker in memory; S2 sends twice. Oracle: marking a failed send as sent passes S1 to S3 and fails S4.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate send-each-person-a-daily-digest --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
