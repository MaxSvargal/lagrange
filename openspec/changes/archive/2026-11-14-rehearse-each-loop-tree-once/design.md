## Context

`Rehearsal.scratch!/2` writes a fixture change named `rehearsal` with the
task "Write lib/a.ex holding `defmodule A do end`"; the change being
rehearsed only chooses where `record/7` writes. `Ops.LoopRehearsal.stale/1`
already lists the open changes whose record names another tree.

## Decisions

### D1. One turn, many records

`run/3` accepts a list. It runs the scratch turn once and, on
`converged`, writes the identical text into each change's directory
(open or newest archived, as `dir/2` resolves today). The record keeps
its fields, so `current?/2` and the gate step need no change.

### D2. All or none

A failed or refused turn writes no record and returns an error naming
every change, so no change holds a record of a turn that did not
converge.

### D3. One land commit

`Ops.Land` runs `mix lagrange.loop rehearse NAME...` once over
`pending/2` and commits all records with the subject "Rehearse N open
changes" and the changes listed in the body.

## Risks

- A future rehearsal that does read its change would need per-change
  turns again. Then it splits by the inputs it reads, and this record of
  the reason stays in the requirement.
