## Context

`coding-loop/FR-562` measures each seat's coding share and idle minutes by cause; `coding-loop/FR-561` starts approved
work into free slots. Tokens spent per seat are in the loop's run records.

## Decisions

- **D1. The floor is measured, not set.** The bound is the tokens the seats spent in the last 24 hours, so it follows
  the fleet without a setting.
- **D2. Gaps come through a behaviour.** `Lagrange.Loop.GapSource.gaps/1` returns `%{id, title, capability, text}`
  rows; the package names no product, and Lagrange's own source reads the unlinked-scenarios baseline.
- **D3. A draft must be ready.** Each written draft passes `mix openspec.check` with it named (`verification/FR-9125`), with `--fix`;
  one that does not is deleted and its gap named in the item, so no unready draft reaches a person.
- **D4. One batch item.** One inbox item per pass lists the drafts with their estimates, for approval in one act.
- **D5. Once a day, twice the shortfall.** Bounds the agent spend of a pass and the review load of a batch.

## Risks / Trade-offs

- [Low-value drafts] -> a gap source orders its gaps; the pass takes them in that order and a person rejects a batch
  item with one act.

## Evidence

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`:
`ops/baselines/unlinked_scenarios.baseline` holds 1051 lines, each a scenario of the living specs with no linked test;
852 open changes, 750 of them approved. The owner's question the same day (translated): "an endless coding conveyor
with no stops?"

## Forward review

### Related changes

- Builds on `keep-each-seat-full-of-coding-sessions` (`coding-loop/FR-562`) and
  `check-a-change-ready-before-it-is-approved`. Drafts it writes are approved after
  `rehearse-a-change-before-it-is-approved`.

### Options

Two-way door: with no `gap_sources:` nothing runs.

### Load and time budget

One pass a day; its turns are bounded by twice the shortfall in tokens.

### Complexity

O(gaps read) per pass.

### Resource bounds

Drafts up to twice the shortfall; one inbox item per pass.

### Recursion and re-entry

A pass marks its time; the next runs 24 hours later at the earliest.

### Failure and degraded mode

A source that raises is named in the item and the pass goes on with the next source.

### Security and tenancy

A gap source runs inside the loop's account and reads the product's own repository.

### Public interface

Behaviour `Lagrange.Loop.GapSource` (`gaps/1`), setting `gap_sources:`, metadata `origin: gap`.

### Observability

The inbox item; `metrics` `no_work` hours per seat.

### Second and third step

A product's parity source; a gap source from nightly selection misses (`coding-loop/FR-1588`).
