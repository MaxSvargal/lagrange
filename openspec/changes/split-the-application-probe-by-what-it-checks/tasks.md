## 1. Characterize first

- [ ] 1.1 Write `packages/lagrange_app/test/lagrange_app/probe_empty_test.exs`: a fixture page that lists no rows of a seeded resource yields one `"check" => "empty"` finding naming the page. Verify it passes on `main`. {tokens: 30000}
  Fault-injection plan: return `[]` from the private `empty/2` in `probe.ex`; the test fails.
- [ ] 1.2 Write `packages/lagrange_app/test/lagrange_app/probe_link_test.exs`: a page no link reaches yields one `"check" => "link"` finding with the pages followed. Verify it passes on `main`. {tokens: 30000}
  Fault-injection plan: make `missed/4` return `[]`; the test fails.
- [ ] 1.3 Write `packages/lagrange_app/test/lagrange_app/probe_coverage_test.exs`: an operation the router serves no form for yields `"check" => "not_covered"`, and `report/1` prints its last line with `probed`, `required` and `pages` keys. Verify it passes on `main`. {tokens: 30000}
  Fault-injection plan: drop `not_covered/3` from the operations section's result; the test fails.

## 2. Move without changing

- [ ] 2.1 Add `LagrangeApp.Probe.State` and `LagrangeApp.Probe.Visitor` by design D2 and D3, and route the 8 process-dictionary sites through `Visitor`. Verify `mix test test/lagrange_app` in `packages/lagrange_app` with the same counts as before, and `git grep -n "Process\.\(get\|put\)" packages/lagrange_app/lib/lagrange_app/probe*` lists only `probe/visitor.ex`. {tokens: 40000}
  Fault-injection plan: have `Visitor.conn/1` always build a new connection; `probe_test.exs` "a signed-in probe updates a visitor row of its own" fails.
- [ ] 2.2 Move the navigation, reads, roles and plans sections into `Navigation`, `Reads`, `Roles` and `Plans` by design D1. Verify the `lagrange_app` tests with unchanged counts and `git diff --stat main -- packages/lagrange_app/test` showing only the files of 1.1 to 1.3. {tokens: 50000}
  Fault-injection plan: swap the `roles` and `plans` calls in `report/1`; the order assertion of 1.3 fails.
- [ ] 2.3 Move the submitting, rows, people and operations sections into `Submit`, `Rows`, `People` and `Operations`, leaving `probe.ex` with the public functions, `start/1`, `started/1` and `ruled/1`. Verify as in 2.2 and that `probe.ex` is under 300 lines (`wc -l`). {tokens: 60000}
  Fault-injection plan: drop the `delete_other` step from `Operations`; a `delete` test in `probe_test.exs` fails.
- [ ] 2.4 Add the `plan()` and `finding()` types and the `@spec`s of design "Target interface" to `LagrangeApp.Probe`. Verify `mix compile --warnings-as-errors` and `mix gatehouse.api` in `packages/lagrange_app`: the api snapshot changes only by the specs. {tokens: 15000}
  Fault-injection plan: type `report/1` as returning `[finding()]`; dialyzer or the snapshot check reports it.

## 3. Bookkeeping and gates

- [ ] 3.1 Re-point the `read_then_filter` and `no_runtime_atoms` seam rows (`ops/seams.exs:225`, `:308`) to the moved files and lower `modules_over_400` in `packages/lagrange_app/complexity.ceiling` to 1. Verify `mix gatehouse.step source_rules` and `mix gatehouse.limits`. {tokens: 10000}
  Fault-injection plan: leave the `read_then_filter` row on `probe.ex`; `source_rules` reports the moved `Enum.filter/2`.
- [ ] 3.2 Run `mix xref graph --source lib/lagrange_app/probe/operations.ex --sink lib/lagrange_app/probe/navigation.ex` and the reverse in `packages/lagrange_app`, then `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate split-the-application-probe-by-what-it-checks --strict`. Verify no path between the two section modules and all green; with `prove-a-refactor-keeps-behaviour` landed, also `mix gatehouse.behaviour --base main` names no changed function. {no-behavior: gate runs} {tier: standard}
