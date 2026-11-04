## 1. Loader

- [x] 1.1 Give `Bookkeeping` the row parser with owner and until, and the kinds table; verify `testing/FR-929/S1`, `S2` and `S3`; oracle: a row dated yesterday fails, and one dated tomorrow passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/debt.ex -- moved the end-date comparison one day late (`Date.before?(date, today)` to `Date.before?(Date.add(date, 1), today)`)
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_test.exs -- "a debt row dated yesterday fails naming its owner; one dated tomorrow passes"
- [ ] 1.2 Move `memory`, `compile_connected`, `boundary_opt_outs` and `old_names` onto it; verify `testing/FR-930/S1` over each, and `mix prepush`.
  Deferred: needs `mix prepush`, which this lane does not run; only `Complexity` and the `DocRules` byte rows were moved onto `Bookkeeping.lower_line/4` (1.3).
- [x] 1.3 Move the write path into `Bookkeeping`; verify `testing/FR-930/S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- made `lower_line/4` rebuild the line from its key and count, dropping the tail
  Caught-by: packages/gatehouse/test/gatehouse/complexity_test.exs -- "a lowered row keeps its owner and end date"
- [x] 1.4 Give the kinds table an owner per file and `headroom:` or `ratchet: :down` per limit kind, and make a lowering write keep the headroom; verify `testing/FR-930/S3`; oracle: a limit kind with neither fails, and a write never raises a row.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping.ex -- dropped `target < count` from `lower_line/4`, so a write sets the row to the measure plus headroom even above the old row
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_test.exs -- "a lowered limit keeps its headroom and is never raised"
- [ ] 1.5 End a reported overflow's step `warned`, and fail an expired or ownerless debt row; verify `testing/FR-059/S1`, `S2`, `S4` and `S6`; oracle: a limit overflow alone leaves the gate passing.
  Deferred: S6 holds (`bookkeeping_debt_test.exs` fails an expired or ownerless row); S1, S2 and S4 need the `warned` step outcome that `stop-the-gates-reporting-green` is finishing, which this lane does not edit.

## 2. Migrate

- [x] 2.1 Build `mix gatehouse.debt.init`; verify on a copy of Lagrange that each debt row gains both fields and each limit row is unchanged.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/debt_init.ex -- shortened the end date from the row's commit day plus 90 days to plus 60 days
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping_debt_init_test.exs -- "each debt row gains its owner and end date, and limit rows stay"
- [ ] 2.2 Run it in Lagrange, and group unlinked rows per capability; verify `mix prepush`.
  Deferred: needs the Lagrange `ratchets:` table, owner decisions per capability and `mix prepush`.
- [x] 2.3 Move `old_names.tsv`'s 64 dates to the column; verify the old-name gate; oracle: a window row past its date fails.
  Fault-injection: ops/lib/gates/source_rules/old_names.ex -- moved each row's end one day late (`Date.after?(today, ends)` to `Date.after?(today, Date.add(ends, 1))`)
  Caught-by: ops/test/gates/old_names_test.exs -- "a window row fails the gate once its own end date has passed"
  Checked instead of `mix prepush`: `ops/test` (one canary test fails on the base commit too) and the five `old_names*` source rules over this tree, each with 0 findings.

## 3. Products

- [ ] 3.1 Take the pin in Reelsberry, and run the tool; verify `mix prepush`.
  Deferred: runs in the Reelsberry product checkout.
- [ ] 3.2 Take the pin in Axonn, and run the tool; verify `mix prepush`.
  Deferred: runs in the Axonn product checkout.
