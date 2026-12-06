## Why

The owner, 2026-12-06 (translated): "an endless coding conveyor with no stops?" A seat pulls the next approved change
into a free slot (`coding-loop/FR-561`) and alerts when it cannot refill (`coding-loop/FR-564`), but when approved
work itself runs out nothing writes the next drafts: a person or the orchestrator notices, reads the gaps and writes
them by hand. The gaps are already on file: 1051 scenarios of this repository's living specs are listed in
`ops/baselines/unlinked_scenarios.baseline` with no test linked (2026-12-06), and a product keeps its own parity list
against the system it replaces.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **A draft pass when approved work runs low (`coding-loop/FR-2066`).** When the estimated tokens of the startable
  open tasks of approved changes fall under what the seats spent in the last 24 hours, the watch runs one draft pass
  a day. It reads gaps from the gap sources the loop settings list (modules of a `Lagrange.Loop.GapSource`
  behaviour; Lagrange's own reads the unlinked-scenarios baseline, a product supplies its parity list), writes one
  draft per gap that passes `mix openspec.check` with it named, until the drafts' estimates reach twice the shortfall, and opens one
  inbox item listing them for approval in one batch. It never approves.

## Non-Goals

- Approval: a person or the orchestrator approves the batch, after the rehearsal of
  `rehearse-a-change-before-it-is-approved`.
- Refilling a seat from approved work: `keep-each-seat-full-of-coding-sessions`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2066` (added).

## Metric

- Hours a seat ran under target with cause `no_work` (`coding-loop/FR-562`) while gaps were on file. Baseline to
  measure in task 2.1. Target: none longer than one day.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gap_source.ex` (new behaviour), `watch.ex`, `inbox.ex`; the loop
  settings key `gap_sources:`.
