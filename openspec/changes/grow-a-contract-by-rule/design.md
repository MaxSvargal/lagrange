## Context

The path today: a lane files an SCR; the task run waits with an ask that
starts "change request filed:" (`runner.ex:1292`); `Inbox.entries/2`
addresses it to the person (`inbox.ex:118`); `PersonQueue` lists it while
its `Status:` is `proposed` (`person_queue.ex:130-135`); `needs_person
--accept` answers it as recommended. `Escalation.reasons/3`
independently keeps the orchestrator from approving a change whose
proposed contract names resources its proposal does not
(`escalation.ex:35`, `61-86`). Approval commits carry `Approved-By:` and
`Approval-Rule:` (`approve.ex:308-319`).

## Decisions

### D1. Classification is a pure function of files

`Gatehouse.OpenSpec.ScrDelta.classify/3` takes the SCR text, the change's
proposed contract and the tree, and returns `{class, reasons}`. It reads
the resources the proposed contract adds against the approved
`contract.yaml`, the platform's resources, and the `resources:` of each
change in the closure of `depends_on`. No network, no model. It extends
the added-resource logic of `Escalation.widened/2` rather than copying it.

### D2. Person-only is checked first, and its list is the existing one plus four

Order: `person-only`, then `generic-extension`, else `ordinary`.
`person-only` is: the SCR's `Blast-radius` is `critical`
(`verification/FR-1120`), the delta removes or reshapes a resource, or it
adds or touches a resource in the sets money, tenant isolation rules,
security, data loss. The sets are listed in the rule (D3), so a person
edits a table, not code. A resource in both a platform package and a
person-only set is `person-only` unless the SCR only *uses* it by
`requires:`.

### D3. One rule table, one trailer, one hold logic

The rule is an entry of `openspec: [approval_rules:]` with `covers:
:scr` (`verification/FR-1108` has `covers` only implicitly maintenance
drafts, so this change adds the key). Mode `shadow` first, `on` by a
person, holds from `coding-loop/FR-029`. The acceptance commit carries
`Approved-By: orchestrator` and `Approval-Rule: scr/generic-extension`,
produced by the trailer function in `approve.ex`; `Person:` names the
author of the commit that last changed the rule. No new status word:
`ScrStatus` still sees `Status: accepted` with a `## Decision`.

Rejected: a separate `scr_rules:` setting, which would give two tables
with two mode switches and two sets of holds.

### D4. Evidence is in the SCR and re-derives

A rule acceptance adds a `## Delta` section (`Classification:`, `Rule:`,
`Evidence:`) ahead of the `## Decision`. The check re-derives the class
from the tree; a stale or hand-edited class is a finding.

### D5. Promotion is a draft, never a move

The loop never edits another package inside a product lane. A candidate
is a capability a change marks `generic: [<name>]` in `.openspec.yaml`
whose artifacts hold no word from the product's glossary
(`CONTEXT.md` or the product's domain doc) and that a second product uses
(its contract `requires:`) or lists in `wants: [<name>]`. The step writes a draft platform change through the lane-new route
(`lane_new.ex`), adds it to the product change's `depends_on`, and the
product task waits on it like any other dependency.

### D6. Metric

`Metrics.Outcomes` adds `scr_by_rule` (by class) and `scr_to_person` to
the rework map at `outcomes.ex:121`. "Person stops avoided" is
`scr_by_rule`.

## Risks

- A wrong rule acceptance lets a contract grow without a person. Mitigation:
  shadow first, D2's closed list, D4's re-derivation, and that growth only
  adds resources declared elsewhere.
- This change waits on `approve-small-work-by-a-standing-rule`. Accepted:
  one rule engine is cheaper than two.
