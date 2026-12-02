## Context

`Gatehouse.Complexity` reads `complexity.ceiling` per package, reports
and never blocks. `budget-the-ratchets-with-headroom` (approved) gives
every ratchet a band so an honest edit does not trip a row it did not
move.

Reuse record: the `complexity.ceiling` file and its writer,
`Gatehouse.Bookkeeping` lowering, the approved band. New: two rows and
a blocking check that reads them.

## Decisions

### D1 A separate blocking check over the same file

`Gatehouse.PackageBudget` reads `modules` and `lib_lines` and blocks;
`Gatehouse.Complexity` keeps its non-blocking rows. Alternative: make
`Complexity` blocking (rejected: its other rows are advice).

### D2 Modules and lines

Axonn's D2 counts modules; `keep-the-core-compact` D3 counts lines and
modules. Both: a package can grow by fat modules as well as many.
Nested `defmodule` counts once each.

### D3 The reason lives on the row

`modules 470 the provider adapters moved in from payments` reads in the
diff that raises it. Alternative: a commit trailer (rejected: lost from
the file a later reader opens).

## Risks

- A lane that adds a module to a full package fails late; the brief
  for a context names the package's remaining room.

## Open questions

None. Margin and rows follow the approved band and
`keep-the-core-compact` D3.
