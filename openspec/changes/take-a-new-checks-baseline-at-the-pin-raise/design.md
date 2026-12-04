## Context

`Gatehouse.Copies.exemption_findings/4` fails a row that the base's
`copies.exemptions` lacks. The base is the fork point with the base ref;
a pin raise is a branch off that base, so its rows are always new. The
upgrade (`mix lagrange.upgrade`) rewrites the pin, runs the upgraders,
the playbook, the skills and the prewarm lock, then `mix precommit`, and
writes the commit message; it never commits.

Reuse record: `Gatehouse.Check` (the check behaviour, tier extension),
`Gatehouse.Copies.copies/2` (the findings before rows),
`Gatehouse.Bookkeeping.row/2` and its `owner:`, `until:` and `change:`
annotations, `Gatehouse.Base.fork/2`, `Gatehouse.GitPins` (the pin a
lock records), and the upgrade's `finish/4` step list. New: one optional
callback, one upgrade step, one acceptance function.

## Decisions

### D1 A check declares its baseline through `baseline/1`

`Gatehouse.Check` gains the optional callback
`baseline(root) :: %{file: Path.t(), rows: [String.t()]}`: the row file
the check reads and the rows that make every current finding pass. The
copies check returns one row per copy, keyed as
`exemption_findings/4` matches it, reason `taken at the pin raise`.
Alternative: a list of row files in `.gatehouse.exs` (rejected: the check
already knows its file and its row shape; a second table drifts).

### D2 The upgrade runs the new checks' baselines before `precommit`

In `finish/4`, after the prewarm step and before `precommit`, the task
lists the modules implementing `baseline/1` at the new ref. A check is
new when its source file, relative to the framework checkout, is absent
at the old ref (`git cat-file -e OLD:PATH` in `LAGRANGE_PATH` or
`deps/lagrange`). For each new check with findings it appends the rows to
the file, annotated `owner:` (the product's `git config user.email`),
`until:` (90 days from today), `change:` (`retire-<check>-baseline`) and
`pin:` (the new ref), prints each row and adds a `Baselines:` line per
file to the message. `--dry-run` lists the step as planned with its row
count. A check that is not new is skipped.

### D3 One acceptance rule beside the base-held rule

`Gatehouse.Baseline.taken_at_raise?(root, row, check)` is true when the
row's `pin:` equals the Lagrange pin the tree's `mix.lock` records, the
base's `mix.lock` records another pin, and the check's source is absent
at the base's pin. The copies check calls it before its "the base does
not hold this row" finding. It is a pure read of the tree, so it holds
for the upgrade's own uncommitted precommit, the commit hook and the
push alike. Once the raise lands, the base holds the rows and the rule
is never needed again; a later raise meets a check the base's pin has.

### D4 An unreadable old pin refuses

When the framework checkout cannot answer whether the old pin holds the
check, the row stays refused and the finding names the checkout and the
command that fetches it. A refused pin raise loses no data; an accepted
row from an unreadable history could hide a copy.

## Enforcement

The rule is enforced by the copies step of `mix gatehouse.tier` in the
product's precommit and prepush, through `Gatehouse.Copies.findings/2`.

## Risks

- A row written with a `pin:` the tree does not record (a hand edit)
  fails as today.
- A check moved to another file between the pins reads as new; its rows
  are then accepted once more at that raise. The next raise does not
  repeat it.

## Open questions

None.
