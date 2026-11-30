## Evidence

Measured 2026-11-25 on 130 (Lagrange origin/main 61469e52a, RESHER
origin/main 2db917e64), for the owner's report of 2026-11-26:

- No `.openspec.yaml` of either repository carries a planned date: the
  keys in use are schema, created, status, level, depends_on,
  blast_radius, autonomy, stream, origin, priority (88 Lagrange files),
  metric, skip_specs, guards, capabilities, version; RESHER adds goal,
  milestone (28) and exclusive (16).
- RESHER's `docs/roadmap.md` lays out milestones M0 to M18 with the
  changes that close each one, and states no date, duration or calendar.
- 561 Lagrange and 113 RESHER changes are approved or in progress; none
  has a baseline, so the first baseline must be one person commit per
  repository.
- The console's state history already keeps every value change of a
  subject, so a slip's trend over weeks needs no new store once the slip
  is a field of the change's value.

## Context

A baseline is a decision, not a measurement: the forecast at approval is
the plan the approver accepted. Keeping it in `.openspec.yaml` puts it
beside the approval in the same commit and makes a re-plan a reviewed
commit with a reason.

## Goals / Non-Goals

Goals: one planned start and end per change, fixed until a person moves
it; slip in days with a cause; one item when a slip passes the threshold.

Non-Goals: forecasting, drawing, budgets.

## Decisions

- D1. Format: `baseline: {start: 2026-12-01, end: 2026-12-20, tasks: 12, at: 2026-11-26}`
  in `.openspec.yaml`, written through `Gatehouse.OpenSpec.Metadata`.
  Dates are days; the forecast's late end is not baselined, the band is a
  forecast property.
- D2. Source: approval and the baseline task read
  `.git/gatehouse/forecast.json` (`coding-loop/FR-936`). gatehouse_openspec
  does not depend on lagrange_loop; the file is the interface. A change the
  forecast left unplaced gets no baseline, and the command names its
  reason.
- D3. A person act. Moving a baseline changes what counts as late, so the
  baseline task refuses `GATEHOUSE_ACTOR` agent or runner, like a priority
  commit; approval by the orchestrator under a standing rule writes the
  first baseline as part of approving.
- D4. Cause order: `scope`, then `dependency`, then `rate`, because scope
  growth and a late dependency are both things the plan's owner can act on
  and rate is the remainder.
- D5. The `slip:` item follows the item rules of the loop store (one per
  key, closed by its condition) and carries no automatic action.

## Risks

- `--all` on 561 changes is one large metadata commit; it touches only
  `.openspec.yaml` files and is judged by its metadata like a priority
  commit (`judge-a-priority-commit-by-its-metadata-alone`).
- A forecast that is poor at approval makes a poor baseline; the slip
  shows it within weeks and a person re-plans with a reason.
