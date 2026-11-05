## Context

There are 104 ratchet files plus `docs/agents/rules.count` and `openspec/specs/obligations.lock`. `Gatehouse.Bookkeeping` (`row/2`, `stale/3`, `bookkeeping.ex:27,175-188`) serves complexity, suite checks, spec bytes, surface and doc rules. `memory`, `compile_connected`, `boundary_opt_outs` and `old_names` parse their own. The annotation regex takes one token to end of line. `Complexity.write` lowers the digit by regex and keeps the tail (`complexity.ex:52-79`), and `lower_row` is at `maintain.ex:220`. Date precedents are `quarantine: {"max", ~D[...]}` (`quarantine_test.exs:54`) and deprecation `--fail-after 30`.

## Goals / Non-Goals

**Goals:** debt ends on its own unless someone chooses to extend it, in a commit.

**Non-Goals:** a debt dashboard. The file and the gate are enough.

## Decisions

### D1. Two kinds of row

```
key count                                  # limit
key count # owner: @name until: 2027-03-01 # debt
```

A limit is a budget chosen on purpose. A debt row allows a violation of a rule. The kinds are declared per file in one table in Gatehouse: debt files are unlinked scenarios, boundary opt-outs, internal references, framework keys, registries and `old_names.tsv`. Rejected: dates on every ceiling, because a complexity budget does not expire, and rows that expire without meaning anything teach people to bump dates.

### D2. One owner is a person or a change id

`owner:` holds a handle or a change id, since `test.ceiling` already uses `# change: id`. A change id's date comes from the row too, so an archived change does not keep debt alive silently. Bookkeeping fails on an archived change id.

### D3. `old_names.tsv` joins by columns

It adds `owner` and `until` columns, and its 64 free-text dates are parsed once by the migration. The file-wide constant at `old_names.ex:13` goes.

### D4. Migration is a tool

`mix gatehouse.debt.init` writes owner and `until` on each debt row: owner from `git log` on that row's first commit, date `landing + 90 days`. Unlinked rows are grouped by capability with one date per group, so 1,099 rows do not need 1,099 decisions. Rejected: writing them by hand.

### D5. An overflow carries its first reported date

An overflow is a measure over a limit row, which `testing/FR-059` reports and never fails. A row whose measure is over it gains `# seen: 2026-11-05` from the write path the day it is first reported, and loses it when the measure falls back under the row. Past 14 days, with no `owner:` and `until:` on the row, the gate fails and names `mix gatehouse.debt.own ROW`, which writes both. The row is then debt under D1, so its end date fails it later through `testing/FR-929`. A row with no `seen:` counts from the last commit that changed its file, so an overflow nobody stamped does not live forever. The migration (task 2.1) stamps today's overflows, which gives each warning of 2026-11-05 its 14 days. The grace sits in `.gatehouse.exs` as `warnings: [grace_days: 14]`.

Alternative: read the first reported date from `Gatehouse.Catches`'s ledger. Rejected, because the ledger is uncommitted and per machine (`learn-from-each-incident`, `catches.ex:4`), so two machines would disagree on a verdict. Alternative: fail every overflow at once. Rejected, because `testing/FR-059` exists so that an honest change can go over a budget while a reviewer decides.

`specify-the-core-before-more-tooling` makes spec bytes hold or block outright. When it lands, spec bytes leaves this rule. The doc and hygiene ceilings stay under it.

`lane/resher-proposals` rewrites this change's `testing/FR-059` as a MODIFIED requirement, listing the failures that are exceptions to it. When the two merge, that list names `testing/FR-1025` too.

### D6. Enforcement

| Rule | Mechanism |
|---|---|
| Debt ends | Date check in `Bookkeeping`, run by every debt gate |
| Every debt file has the shape | The kinds table. A file absent from it fails in `FR-924`'s dead path check. |
| Writes keep tails | `FR-930/S2` |
| A warning nobody owns ends | `FR-1025`, the `seen:` date in `Bookkeeping` |

### Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Bookkeeping` | Extended as the one loader. |
| `quarantine: {"max", ~D[...]}` | Adopted as the date precedent. |
| `testing/FR-300` deprecation date check | Adopted as the behaviour past a date. |
| `testing/FR-016` | Kept. The baseline still only shrinks. |
| `Complexity.write` | Moved into `Bookkeeping`, since it already keeps tails. |

## Risks / Trade-offs

- [People bump dates by habit] → A bump is visible in review, and `gatehouse.debt` can list bump counts later if that happens. Not built now.
- [A surprise failure 90 days out] → `mix gatehouse.run` warns 14 days before a date, through the `warned` outcome.
- [Date gates make old commits fail] → Dates compare against the clock, so a rerun of an old commit can fail. `git bisect` passes `GATEHOUSE_TODAY`.

## Migration Plan

Land the loader, then the tool, then dates in Lagrange. Products get rows when they take the pin. Rollback is a revert, and tails remain harmless comments.

## Open Questions

None that change what gets built.
