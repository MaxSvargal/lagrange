## Context

The path today: a lane files an SCR; the task run waits with an ask that
starts "change request filed:"; `Inbox.entries/2` addresses it to the
person (`inbox.ex:118`); `PersonQueue` lists it while its `Status:` is
`proposed` (`person_queue.ex:130-135`); `needs_person --accept` answers it
as recommended (`gatehouse.needs_person.ex:6-8`). `Escalation.reasons/3`
independently keeps the orchestrator from approving a change whose
proposed contract names resources its proposal does not
(`escalation.ex:35`, `61-86`).

## Decisions

### D1. Classification is a pure function of files

`Gatehouse.OpenSpec.ScrDelta.classify/3` takes the SCR text, the change's
proposed contract and the tree, and returns `{class, reasons}`. It reads:
the resources the proposed contract adds against the approved
`contract.yaml`; the platform's resources (modules under the platform
packages, via the existing `Contract` resource keys); and the
`resources:` of each change in the closure of `depends_on`. No network, no
model. A model may propose the SCR; it does not classify it.

### D2. The person-only list is closed and checked first

Order: `person-only` (a resource removed or reshaped, or any added or
touched resource in the money, tenant-isolation, security or data-loss
sets, or an SCR whose `## Blast radius` is `critical`), then
`generic-extension`, else `ordinary`. The sets are listed in
`openspec/config.yaml` under `openspec: [scr_rules:]` so a person edits
the list, not code. A resource in both a platform package and a person-only
set is `person-only`: accounts that carry tenant isolation rules are the
person's even when the platform provides them, unless the SCR only
*uses* them by `requires:` (no new resource, no reshape).

Rejected: classifying by the resource's package name. A package name says
nothing about what a resource guards.

### D3. The acceptance is the existing acceptance, with evidence

No new status word. A rule acceptance is an ordinary `Status: accepted`
with `## Decision` `By: orchestrator (rule generic-extension)` and the
`## Delta` section ahead of it. `ScrStatus` already requires `By:`,
`Date:` and `Rationale:` (`scr_status.ex:4-10`); this adds a check that a
`By:` naming a rule has the section, and that the section's evidence
re-derives under `ScrDelta.classify/3` (a stale or edited class is a
finding). The standing permission (`approve-small-work-by-a-standing-rule`)
is the authority; this change does not widen who may write a `Decision:`.

### D4. Promotion is a draft, never a move

The loop never edits another package inside a product lane. A promotion
candidate is a capability whose artifacts (proposal, design, contract)
hold no product noun from the product's glossary and that a second product
uses (its contract `requires:` or its tree names it) or lists in a
`wants:` line. The step writes a draft platform change through the
existing lane-new route, adds it to the product change's `depends_on`,
and parks the product task on the dependency like any other. A false
candidate costs one draft a person can drop.

### D5. Metric

`Metrics.Outcomes` already counts SCR rework per change
(`outcomes.ex:112-123`). It adds `scr_by_rule`, by classification, and
`scr_to_person`. "Person stops avoided" is `scr_by_rule`; the report
prints both so the rate is visible.

## Risks

- A wrong rule acceptance lets a contract grow without a person. Mitigation:
  D2's closed person-only list, D3's re-derivation, and that growth only
  adds resources already declared elsewhere.
- Promotion drafts that nobody wants. Mitigation: D4 needs a second user or
  a stated want.
