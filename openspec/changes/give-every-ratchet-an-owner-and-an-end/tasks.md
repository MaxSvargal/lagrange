## 1. Loader

- [x] 1.1 Give `Bookkeeping` the row parser with owner and until, and the kinds table; verify `testing/FR-929/S1`, `S2` and `S3`; oracle: a row dated yesterday fails, and one dated tomorrow passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex -- moved the end-date comparison one day late (`Date.before?(date, today)` to `Date.before?(Date.add(date, 1), today)`)
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs -- "a debt row dated yesterday fails naming its owner; one dated tomorrow passes"
- [x] 1.2 Move `memory`, `compile_connected`, `boundary_opt_outs` and `old_names` onto it; verify `testing/FR-930/S1` over each, and `mix prepush`.
  Fault-injection: packages/gatehouse/lib/gatehouse/memory.ex -- held every memory row (`held?/2` always true), so no row was stale
  Caught-by: packages/gatehouse/test/gatehouse/dead_paths_test.exs -- "a memory row naming no gate step fails, naming the row"
  Fault-injection: packages/gatehouse/lib/gatehouse/compile_connected.ex -- held every edge in `stale/2`
  Caught-by: packages/gatehouse/test/gatehouse/compile_connected_test.exs -- "an accepted edge no longer measured is stale, and dropping it keeps the other rows' notes"
  Fault-injection: packages/gatehouse/lib/gatehouse/boundary_opt_outs.ex -- held every app in `stale/2`
  Caught-by: packages/gatehouse/test/gatehouse/boundary_opt_outs_test.exs -- "a row for an app that is gone fails, and --write drops it keeping the others' notes"
  Checked instead of `mix prepush`: the gatehouse package suite, `mix gatehouse.step layers` and `mix gatehouse.step dead_paths` (both passed), `mix gatehouse.boundary_opt_outs` (no step runs it) and `ops/test`. `old_names` already fails a stale row (`old_names_rows`, `testing/FR-919`, `ops/test/gates/old_names_test.exs`), and 2.3 gave it owner and until columns.
- [x] 1.3 Move the write path into `Bookkeeping`; verify `testing/FR-930/S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- made `lower_line/4` rebuild the line from its key and count, dropping the tail
  Caught-by: packages/gatehouse/test/gatehouse/complexity_test.exs -- "a lowered row keeps its owner and end date"
- [x] 1.4 Give the kinds table an owner per file and `headroom:` or `ratchet: :down` per limit kind, and make a lowering write keep the headroom; verify `testing/FR-930/S3`; oracle: a limit kind with neither fails, and a write never raises a row.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- dropped `target < count` from `lower_line/4`, so a write sets the row to the measure plus headroom even above the old row
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_test.exs -- "a lowered limit keeps its headroom and is never raised"
- [x] 1.5 End a reported overflow's step `warned`, and fail an expired or ownerless debt row; verify `testing/FR-059/S1`, `S2`, `S4` and `S6`; oracle: a limit overflow alone leaves the gate passing.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/suite_checks.ex -- dropped `report: true` from a ceiling overflow's finding
  Caught-by: packages/gatehouse/test/gatehouse/reported_overflow_test.exs -- "a package's counts over their rows are reported"
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.graph.ex -- dropped `"baseline"` from the reported rules, so an edge over its row fails `--check`
  Caught-by: packages/gatehouse/test/gatehouse/reported_overflow_test.exs -- "a domain edge over its baseline is reported"
  S6 holds in `bookkeeping_debt_test.exs`. The `warned` outcome came with `stop-the-gates-reporting-green` 1.1, so no gate code changed here. S1 is graded on Gatehouse's halves of a product's tests check, a `test.ceiling` row and `Speed`'s slow file; Axonn's own `support_lines` row is its check, run when it takes the pin (3.2).

## 2. Migrate

- [x] 2.1 Build `mix gatehouse.debt.init`; verify on a copy of Lagrange that each debt row gains both fields and each limit row is unchanged.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/debt_init.ex -- shortened the end date from the row's commit day plus 90 days to plus 60 days
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_init_test.exs -- "each debt row gains its owner and end date, and limit rows stay"
- [x] 2.2 Run it in Lagrange, and group unlinked rows per capability; verify `mix prepush`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/scenario_links.ex -- read an unlinked row as its whole trimmed line again, owner and date included
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/scenario_links_test.exs -- "a baseline row's owner and end date leave its scenario id"
  Checked instead of `mix prepush`: `mix gatehouse.step bookkeeping.debt` passed over the tree and blocked when one compile-connected row was dated 2020-01-01; `mix gatehouse.compile_connected` and `mix gatehouse.boundary_opt_outs` read the annotated rows and report only the overflows they reported before; the gatehouse and gatehouse_openspec suites and `mix precommit` passed.
- [x] 2.3 Move `old_names.tsv`'s 64 dates to the column; verify the old-name gate; oracle: a window row past its date fails.
  Fault-injection: ops/lib/gates/source_rules/old_names.ex -- moved each row's end one day late (`Date.after?(today, ends)` to `Date.after?(today, Date.add(ends, 1))`)
  Caught-by: ops/test/gates/old_names_test.exs -- "a window row fails the gate once its own end date has passed"
  Checked instead of `mix prepush`: `ops/test` (one canary test fails on the base commit too) and the five `old_names*` source rules over this tree, each with 0 findings.
- [ ] 2.5 Write `seen:` on an overflowing limit row from the write path, drop it when the measure falls, fail an unowned overflow past the grace, and add `mix gatehouse.debt.own`; verify `testing/FR-1025/S1` to `S5`; oracle: on the current code S1's `mix openspec.check` passes with `spec bytes: reported`.
- [ ] 2.6 Stamp today's overflows in Lagrange with the migration of 2.1; verify the count of `seen:` rows equals the count of reported overflows in one `mix precommit --all` and `mix openspec.check`.

## 3. Products

- [ ] 3.1 Take the pin in Reelsberry, and run the tool; verify `mix prepush`.
  Deferred: runs in the Reelsberry product checkout.
- [ ] 3.2 Take the pin in Axonn, and run the tool; verify `mix prepush`.
  Deferred: runs in the Axonn product checkout.
