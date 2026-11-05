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

`owner:` holds a handle or a change id, since `test.ceiling` already uses `# change: id`. A change id's date comes from the row too, so the row's end date ends the debt whether or not the change is archived.

### D3. `old_names.tsv` joins by columns

It adds `owner` and `until` columns, and its 64 free-text dates are parsed once by the migration. The file-wide constant at `old_names.ex:13` goes.

### D4. Migration is a tool

`mix gatehouse.debt.init` writes owner and `until` on each debt row: owner from `git log` on that row's first commit, date `landing + 90 days`. Unlinked rows are grouped by capability with one date per group, so 1,099 rows do not need 1,099 decisions. Rejected: writing them by hand.

### D5. Limits get headroom, and every file an owner

The kinds table holds, per file, its kind, its owner (a handle or a change
id) and, for a limit kind, `headroom:` (a count) or `ratchet: :down`. A write that lowers a limit row sets it to
`min(old row, measure + headroom)`; `ratchet: :down` is headroom zero,
chosen on purpose and visible in the table. A limit kind that declares
neither fails the kinds check.

Why: a ceiling written at the exact measured value leaves no room for the
next small honest change, so the first commit after it overflows. That
happened to a product's agent docs ceiling, broken by its first new skill.
Under `testing/FR-059` the overflow is only reported, but a report on
every commit is noise people learn to skip. Rejected: headroom for every
file at one global value, because a byte budget and a complexity score do
not share a scale.

Assumption: the owner's "an owner, an end, and headroom or a ratchet-down
rule" applies per kind: debt rows carry the owner and the end (D1, D2),
limit files carry an owner in the table and headroom or `ratchet: :down`.
A limit gets no end date, as D1 decides.

### D6. Report-only ends `warned`

A ceiling overflow ends its step `warned` (the outcome of
`stop-the-gates-reporting-green`), so the summary shows it, and the gate
does not fail for it. An expired or ownerless debt row ends `failed`.

### D7. An overflow carries its first reported date

An overflow is a measure over a limit row, which `testing/FR-059` reports and never fails. A row whose measure is over it gains `# seen: 2026-11-05` from the write path the day it is first reported, and loses it when the measure falls back under the row. Past 14 days, with no `owner:` and `until:` on the row, the gate fails and names `mix gatehouse.debt.own ROW`, which writes both. The row is then debt under D1, so its end date fails it later through `testing/FR-929`. A row with no `seen:` counts from the last commit that changed its file, so an overflow nobody stamped does not live forever. The migration of task 2.1, run by task 2.6, stamps today's overflows, which gives each warning of 2026-11-05 its 14 days. The grace sits in `.gatehouse.exs` as `warnings: [grace_days: 14]`.

Alternative: read the first reported date from `Gatehouse.Catches`'s ledger. Rejected, because the ledger is uncommitted and per machine (`learn-from-each-incident`, `catches.ex:4`), so two machines would disagree on a verdict. Alternative: fail every overflow at once. Rejected, because `testing/FR-059` exists so that an honest change can go over a budget while a reviewer decides.

`specify-the-core-before-more-tooling` makes spec bytes hold or block outright. When it lands, spec bytes leaves this rule. The doc and hygiene ceilings stay under it.

The MODIFIED `testing/FR-059` lists the failures that are exceptions to it, and that list names `testing/FR-1025`.

### D8. Enforcement

| Rule | Mechanism |
|---|---|
| Debt ends | Date check in `Bookkeeping`, run by every debt gate |
| Every debt file has the shape | The kinds table. A file absent from it fails in `FR-924`'s dead path check. |
| Writes keep tails | `FR-930/S2` |
| Writes leave headroom | `FR-930/S3`, the kinds table's `headroom:` |
| Report-only is visible | `FR-059/S1`, `S2`, `S4`: the step ends `warned` |
| A warning nobody owns ends | `FR-1025`, the `seen:` date in `Bookkeeping` |

### D9. Choices made while building

- The kinds table is `bookkeeping: [ratchets:]`, a list of `{globs,
  options}` beside `kinds:`, first match wins. A tracked ratchet file with
  no entry fails in the new `bookkeeping.debt` check, not in `FR-924`'s
  dead path check (D8): the check that reads the table is the one that
  knows a file is missing from it.
- Owner and end date are a tail, `# owner: <handle> until: <date>`, read
  by `Bookkeeping.row/2` the way `# change:` already is.
- One lowering function, `Bookkeeping.lower_line/4`, rewrites only the
  count and keeps every other byte of the line. `Complexity.write` and the
  byte rows of `DocRules` use it.
- A missing row is added at the measure, without headroom: headroom only
  bounds how far a write lowers an existing row.
- `mix gatehouse.debt.init` takes the owner from the row's `# change:`
  when it names one (D2), else from the author of the commit `git blame`
  gives for the line, as `@<mail name>`. A row of a commit older than 60
  days gets 30 days from today instead of `landing + 90 days`, so the
  migration never fails the gate on the day it runs; the owner moves the
  dates per capability in 2.2. It was verified on fixture repositories:
  Lagrange has no `ratchets:` table until 2.2, so the task writes nothing
  there.
- `old_names.tsv` rows that end take two more tab columns, `owner` and
  `until`. The migration moved 27 rows, so the count no longer matches the
  64 the proposal measured. Each window row's `owner:` came out of its
  reason, and its date came from `until <date>` in the reason, or else from
  the old file-wide 2026-12-31. A row with an `until` date fails after that
  date whether or not it is a window row. That covers the one test-fixture
  row whose reason carried a date; it takes the window's owner.
- The memory, compile-connected and opt-out baselines read their rows with
  `Bookkeeping.numbered/2` and drop stale rows with `Bookkeeping.stale/3`,
  so a row's owner and date survive both reads and writes.
  - A memory row is stale when it names neither a `unit:` nor a step of
    either gate. It fails in the dead path check, because that check
    already reads every gate's steps and runs in `precommit`.
  - A compile-connected row is stale when its edge is no longer measured.
    It fails in `mix gatehouse.compile_connected`, which the `layers` step
    runs.
  - An opt-out row is stale when its app is gone. It fails in
    `mix gatehouse.boundary_opt_outs`.
  - Each `--write` drops the stale rows. Running them here dropped one
    gone edge and three gone apps from the Lagrange baselines.
- Lagrange's `ratchets:` table (2.2) has four entries:
  - `boundary_opt_outs.tsv` is debt owned by the change
    `declare-the-public-surface-in-one-place`, which replaces it. Its rows
    took that owner before `mix gatehouse.debt.init` ran, so the tool
    wrote only the dates. The rows are not paid down here.
  - `packages/*/surface.baseline` and `boundary_exemptions.tsv` are owned by
    the same change and stay limits (`ratchet: :down`). Their readers
    compare whole lines, so a tail would break them, and that change
    replaces both.
  - `compile_connected.tsv` and `unlinked_scenarios.baseline` are debt
    owned by `@maxsvargal`, the one author git blame gives.
  - Every other ceiling, baseline, register and lock is a limit with
    `ratchet: :down` and the same owner. That is how they already behaved.
- The design also lists internal references, framework keys and
  registries as debt. They stay limits for now: their readers either
  compare whole lines (`registries.baseline`, `spec_refs.baseline`) or
  are counts that only fall (`framework_vocabulary.tsv`). Making one of
  them debt first needs its reader to read past a row's tail, as
  `ScenarioLinks` now does.
- `ScenarioLinks` reads an unlinked row with `Bookkeeping.row/2`, so the
  owner and date after `#` are not part of its scenario id.
- Unlinked rows take one date per capability: the latest date the tool
  gave any row of that capability. A capability's dates fall between
  2027-01-18 and 2027-01-30. All rows were older than 60 days, so each
  date is either 30 days from the run or landing plus 90 days.
- `mix prepush` was not run (the lane rule). The checks that read these
  files were run instead (see 2.2).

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
- [A surprise failure 90 days out] → The date is in the row a reviewer reads; an early warning is deferred (below).
- [Date gates make old commits fail] → Dates compare against the clock, so a rerun of an old commit can fail.

## Migration Plan

Land the loader, then the tool, then dates in Lagrange. Products get rows when they take the pin. Rollback is a revert, and tails remain harmless comments.

## Deferred

Cut by the owner's simplification review:

- Failing on an owner that is an archived change id (was in D2). Gatehouse
  knows nothing of OpenSpec, and the row's date already ends the debt.
- A percentage headroom. One form, a count, covers the limits today.
- `GATEHOUSE_TODAY` for reruns of old commits, and the 14-day warning
  before a date (was task 2.4). Neither is needed for a debt to end.

## Open Questions

None that change what gets built.
