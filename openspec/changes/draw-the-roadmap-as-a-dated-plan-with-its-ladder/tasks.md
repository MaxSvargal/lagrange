## 1. The dated plan (`monitoring-console/FR-036`)

- [ ] 1.1 Write `monitoring-console/FR-036/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/roadmap_test.exs`, ingesting `openspec.change` states with `forecast` maps and a `forecast.repo/lagrange` subject; red on the base, where `c` is drawn at now. Then make `LagrangeConsole.Schedule` take placement from the reported forecast (design D4), and draw lanes, late-end marks, baselines and slips in the road chart, with labels in both catalogues. {tokens: 70000} {tier: standard}
  Verify: `cd apps/lagrange_console && MIX_ENV=test nice -n 10 mix test test/lagrange_console_web/roadmap_test.exs test/lagrange_console_web/changes_test.exs test/lagrange_console_web/chart_test.exs --max-cases 2` green.
  Fault-injection plan: fall back to placing a row at now when its forecast start is later; S1 must fail. Show the slip without the threshold mark; S2 must fail.

## 2. Ladder and finish dates (`monitoring-console/FR-037`)

- [ ] 2.1 After 1.1, write `monitoring-console/FR-037/S1` first in the same file; red until the marks exist. Then add rung and rank labels, the critical links, the stream, repository and milestone finish marks, lane collapse (design D2) and the ladder view (design D3). {tokens: 60000}
  Verify: `cd apps/lagrange_console && MIX_ENV=test nice -n 10 mix test test/lagrange_console_web/roadmap_test.exs --max-cases 2` green.
  Fault-injection plan: draw the link from the start of `a`; S1 must fail on the link's x. Order the ladder by name; S1 must fail when ranks differ from names.

## 3. Missing data (`monitoring-console/FR-038`)

- [ ] 3.1 After 1.1, write `monitoring-console/FR-038/S1` and `S2` first in the same file, in English and in Russian; red on the base. Then add the unplaced list, `forecast not reported` and the held marks, with catalogue entries. {tokens: 30000}
  Verify: `cd apps/lagrange_console && MIX_ENV=test nice -n 10 mix test test/lagrange_console_web/roadmap_test.exs --max-cases 2` green.
  Fault-injection plan: draw unplaced changes at now; S1 must fail. Draw FR-003 placements when no forecast is reported; S2 must fail.

## 4. Gates

- [ ] 4.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate draw-the-roadmap-as-a-dated-plan-with-its-ladder --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
