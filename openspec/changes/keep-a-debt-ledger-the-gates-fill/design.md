## Context

The proposal lists the sources. Each is already read by a gate or a
command on the base: `Gatehouse.Tests.Quarantine` parses quarantine tags,
`Gatehouse.Bookkeeping.Debt` reads `debt: true` ratchet rows,
`Gatehouse.Tests.TimeCeiling` keeps `median:<path> <ms>` rows,
`Gatehouse.OpenSpec.Roadmap` reads changes and tasks, and the journal of
`keep-one-journal-and-one-cause-vocabulary` holds parks and
`Gatehouse.Cause.open/2` says which are open.

## Goals / Non-Goals

Goals: one entry shape; entries computed from sources at each read, so
no gate writes a tracked file; a marker the work adds cannot land
without an annotation; a budget and due work. Non-goals: the proposal's.

## Decisions

### D1. The ledger is computed, not stored

`Gatehouse.OpenSpec.Debt.entries(root, opts)` reads every source and
returns entries; nothing is written to the tree. An entry is

    %{id, what, where, origin, metric, cost, expiry, closing}

`id` is the first 12 hex of SHA-256 over origin, where and what, so an
entry keeps its id while its source holds it. `where` is `path:line`, a
path, or `change/task`. `expiry` is a date or nil; `closing` a change id,
a `@handle` or nil.

| origin | source | what | metric, cost | expiry | closing |
|---|---|---|---|---|---|
| `quarantine` | quarantine tags | the test | `unguarded_tests`, 1 | tag date + 14 days | owner when it is a change |
| `skip` | `@tag :skip`, `@moduletag :skip`, `@describetag :skip` | the test or file | `unguarded_tests`, 1 | annotation date | annotation |
| `todo` | `TODO`, `FIXME`, `XXX`, `HACK` comments | the comment's first word run | `todos`, 1 | annotation date | annotation |
| `exclusion` | `# sobelow_skip`, `# credo:disable-for-`, `@dialyzer {:nowarn` | the rule | `exclusions`, 1 | annotation date | annotation |
| `ratchet` | rows of `debt: true` ratchet files | the row's key | `ratchet_rows`, 1 | the row's end date | the row's owner when it is a change |
| `deferred` | open tasks of approved changes with a `Blocked:` line | the task | `blocked_tasks`, 1 | none | the change |
| `measurement` | open tasks of approved changes marked `{no-behavior: measurement}` | the task | `open_measurements`, 1 | none | the change |
| `parked` | open `park` stops of the journal | the task | `parked_hours`, the age | none | the change |
| `slow_test` | `median:` rows over `debt: [slow_ms:]` (10000) | the file | `slow_ms`, ms over | none | none |
| `pin` | `debt: [pins: [{dep, checkout}]]` | the dependency | `commits_behind`, the count | none | none |
| `manual` | rows of `debt: [ledger:]` (TSV: what, where, metric, cost, expiry, closing) | the row | its metric and cost | its expiry | its closing |

A marker without an annotation (one older than this change) is still an
entry, with nil expiry and closing. An entry with nil expiry is due when
it has been seen for `debt: [default_days:]` (30) days; the first
sighting is the first `debt_total` event that counted its id (D3).

### D2. The marker check reads only added lines

`Gatehouse.DebtMarkers` is a `Gatehouse.Check` over the lines added
since `HEAD` in `*.ex`, `*.exs` and `.gatehouse.exs` files, and untracked
files whole, the scope `Gatehouse.SourceRules.NewExports` uses. A marker
is read only where a line starts with it after indentation: a comment
line (`# TODO ...`), a tag line (`@tag :skip`) or an attribute line
(`@dialyzer {:nowarn...`), so a marker quoted inside a string or a
fixture is not one. A marker
of D1's `skip`, `todo` or `exclusion` rows passes when its line or the
line above holds `debt: CLOSING YYYY-MM-DD` in a comment, CLOSING an open
change under `openspec/changes/` or a `@handle`, and the date after
today. Anything else is a blocking finding naming the file, the line,
the marker and the missing part. An ExUnit `exclude:` of a tier tag
selects a tier and is not a marker. The annotation parser,
`Gatehouse.DebtMarkers.Annotation`, is shared with the ledger's sources.

### D3. Budget, trend and the due draft

`debt: [budget: N]` is the number of entries the repository accepts
(default unset: no overrun). `mix gatehouse.debt` prints entries by
origin with their cost per metric, `budget: COUNT of N`, the expired
entries, and the trend: the entry count now, 7 and 28 days ago, from
`debt_total` events. It appends one `debt_total` event per UTC day with
the count, the cost per metric and the ids (the journal's key rule
holds; ids are keys). `--json` prints the same as JSON.

`mix gatehouse.debt due` lists the due entries: expired, plus, when the
count is over the budget, the costliest entries by cost in their metric
until the rest fits. `--write` writes `openspec/changes/pay-the-debt-due-<date>/`
with `.openspec.yaml` (`status: draft`, `priority: 0`, `origin: debt`,
`level: process`), a `proposal.md` naming each entry, and `tasks.md`
with one task per entry naming its where, origin and closing change. A
draft of the same date is rewritten; no due entry writes nothing.
Approval is the repository's rule for drafts; the steward of
`print-the-delivery-vitals-and-alert-on-thresholds` runs `--write` once a
day.

### Enforcement

`debt_markers` is a blocking precommit step in Lagrange's `Ops.Gates`;
`testing/FR-1440/S1` fails a check that passes an unannotated marker.
The ledger, the budget and the due writer exit 0 in every case
(`testing/FR-1441/S3`).

### Reuse record

- `Gatehouse.Tests.Quarantine`: its tag regex adopted for the
  `quarantine` source.
- `Gatehouse.Bookkeeping.Debt` and `Gatehouse.Bookkeeping.settings/1`:
  adopted for the `ratchet` source.
- `Gatehouse.Tests.TimeCeiling`: its row format adopted for `slow_test`.
- `Gatehouse.OpenSpec.Roadmap.build/1`: adopted for changes and tasks.
- `Gatehouse.Cause.open/2`: adopted for `parked`.
- `Gatehouse.SourceRules.NewExports`: its added-lines scope adopted for
  D2.
- `Gatehouse.Bookkeeping.Debt` as the ledger itself: considered and not
  adopted; it is a file check with a blocking past-date rule, and this
  ledger never blocks.

## Risks / Trade-offs

- A computed ledger re-reads every source on each call (tens of files and
  the journal). Accepted: it runs daily and on demand, never in a gate.
- An annotation can name a far date. Accepted: the budget and the trend
  show it; the default-days rule bounds an unannotated entry.

## Migration Plan

Existing markers become entries with nil expiry; none blocks. The
`debt:` section is optional; without it the defaults hold and no budget
applies.
