## 1. Loader

- [ ] 1.1 Give `Bookkeeping` the row parser with owner and until, and the kinds table; verify `testing/FR-929/S1`, `S2` and `S3`; oracle: a row dated yesterday fails, and one dated tomorrow passes.
- [ ] 1.2 Move `memory`, `compile_connected`, `boundary_opt_outs` and `old_names` onto it; verify `testing/FR-930/S1` over each, and `mix prepush`.
- [ ] 1.3 Move the write path into `Bookkeeping`; verify `testing/FR-930/S2`.

## 2. Migrate

- [ ] 2.1 Build `mix gatehouse.debt.init`; verify on a copy of Lagrange that each debt row gains both fields and each limit row is unchanged.
- [ ] 2.2 Run it in Lagrange, and group unlinked rows per capability; verify `mix prepush`.
- [ ] 2.3 Move `old_names.tsv`'s 64 dates to the column; verify the old-name gate; oracle: a window row past its date fails.
- [ ] 2.4 Add the 14-day warning; verify a row dated 10 days out reports `warned`.
- [ ] 2.5 Write `seen:` on an overflowing limit row from the write path, drop it when the measure falls, fail an unowned overflow past the grace, and add `mix gatehouse.debt.own`; verify `testing/FR-1025/S1` to `S5`; oracle: on the current code S1's `mix openspec.check` passes with `spec bytes: reported`.
- [ ] 2.6 Stamp today's overflows in Lagrange with the migration of 2.1; verify the count of `seen:` rows equals the count of reported overflows in one `mix precommit --all` and `mix openspec.check`.

## 3. Products

- [ ] 3.1 Take the pin in Reelsberry, and run the tool; verify `mix prepush`.
- [ ] 3.2 Take the pin in Axonn, and run the tool; verify `mix prepush`.
