## 1. The line

- [x] 1.1 Write `verification/FR-1380/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metric_line_test.exs` with fixture trees; S1 is red on the base, where no check reads `metric:`. Then add `Gatehouse.OpenSpec.MetricLine`, register it in `Gatehouse.OpenSpec.checks/0` and `ops/lib/gates.ex`, and add the `approve.no_metric` refusal (design D1 to D3). Verify S1 to S4 and `approve_test.exs`. Oracle: a check that ignores `created:` fails S3; a name regex without anchors passes `Turn Time` in S2.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metric_line.ex -- `problem/2` ignoring `created:` (any dated draft judged); the name regex without its `\A` and `\z` anchors
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metric_line_test.exs:68 -- "an older draft, an approved change and a tree without metric_from are not judged"; :56 -- "a malformed name or direction fails, a well-formed line passes"
- [x] 1.2 After 1.1, set `metric_from: "2026-11-21"` under `openspec:` in `.gatehouse.exs` and name the line in the `openspec-propose` skill. Verify `mix gatehouse.openspec.check` passes on the tree. {no-behavior: configuration and text}
  Decision: `metric_from: "2026-12-04"`. On 2026-12-03, 42 open drafts created from 2026-11-21 had no `metric:` line, so 2026-11-21 would fail the tree; design D2 keeps older drafts unjudged rather than guessing their lines.

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate declare-the-metric-a-change-moves --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate declare-the-metric-a-change-moves --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 1 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
