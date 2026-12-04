## Why

On 2026-11-12 RESHER change 151 filed a spec change request because its
contract needed resources, accounts and tenancy, that its proposal did not
name. The loop parked the task and waited on a person, although the
platform already provides both. Three code paths make that stop certain:

- `Gatehouse.OpenSpec.Escalation.widened/2`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex:61-86`)
  leaves every resource or app a proposed contract names beyond its
  proposal to the person (`verification/FR-1008`), whatever the resource.
- `Lagrange.Loop.Inbox.entries/2`
  (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:118-119`) addresses
  every ask that starts "change request filed:" (written at
  `runner.ex:1292`) to the person, without reading the request.
- `Gatehouse.OpenSpec.PersonQueue` lists every open SCR
  (`person_queue.ex:109-141`), and `needs_person --accept` answers one "as
  recommended" (`gatehouse.needs_person.ex:6-8`) with a `## Decision` by a
  named author (`scr_status.ex:121`, `verification/FR-1121`). Nothing
  records why a request was small enough to accept by rule.

## What exists, and what this change reuses

A survey of the tree on 2026-11-12:

| Mechanism | Where | Verdict |
|---|---|---|
| Approval trailers `Approved-By: person\|orchestrator\|runner` and `Approval-Rule:` (`by-name`, `outside-the-escalation-list`, a rule name) | `approve.ex:308-319`, `plan_run.ex:423-424` | Reused. An SCR acceptance commit carries the same two trailers. |
| Standing approval rules: `openspec: [approval_rules:]`, `shadow` and `on` modes, `per_day`, holds on red base or revert (`verification/FR-1108`, `FR-1109`, `coding-loop/FR-028`, `FR-029`) | open change `approve-small-work-by-a-standing-rule` (deferred, maintenance drafts only) | Reused. SCR rules become a second `covers:` kind of the same table, so one table, one mode switch and one set of holds. Its Deferred note ("build it when a product asks for its first rule") is met by this request. |
| SCR status words, `## Decision` with `By:`, `Date:`, `Rationale:` (`verification/FR-1121`); `Blast-radius` of an SCR (`verification/FR-1120`) | open change `queue-every-persons-decision-in-one-place`; `scr_status.ex`, `person_queue.ex` | Extended: a `By:` that names a rule needs a `## Delta`. |
| Accepted SCR rewrites a task (`verification/FR-1135`, `Scr.accepted?/1`, `scr.ex:23-24`) | open change `let-an-accepted-scr-rewrite-the-task-it-covers` | Unchanged; a rule acceptance counts as accepted there. |
| Escalation list: principles, settings, `critical`, widened contract (`verification/FR-1008`, `escalation.ex:35`) | `escalation.ex` | Extended: a widened contract an SCR classified `generic-extension` is not a reason. |
| SCR rework count (`outcomes.ex:110-121`) | `metrics/outcomes.ex` | Extended with the rule/person split. |
| Extension contract, `let-extensions-extend-the-host` | archive `2026-10-29-add-the-extension-contract` | Not a fit: runtime extension points, nothing about moving a product feature into a package. |
| `promoted.tsv`, `promoted_pointers.ex` | archived scenarios | Not a fit: promotes tests, not features. |
| Standing permissions (`~/.claude/standing-permissions.md`) | owner's user config, outside the repository | Not a fit as authority: not versioned or checked. Rule tables live in `.gatehouse.exs`, which agents cannot edit (`verification/FR-1003`). |

## What Changes

- **A classifier** (`verification/FR-1190`), new: nothing reads what an
  SCR changes. It reuses `Contract.parse/1` and the added-resource logic of
  `widened/2`.
- **A rule decision** (`verification/FR-1191`): routing, the `## Delta`
  evidence and the trailers, on top of FR-1108's rule table and FR-1121's
  decision section.
- **A metric** (`verification/FR-1192`): extends the SCR count of
  `outcomes.ex`.
- **A promotion draft** (`coding-loop/FR-323`), new: no mechanism moves a
  product capability into a package.

## Non-Goals

- A second rule table, mode switch or hold logic. All come from
  `approve-small-work-by-a-standing-rule`.
- Classifying by taste: a doubt is `ordinary` and goes to the person.
- Editing an approved `contract.yaml`, or editing a platform package from
  a product lane.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1190` to `FR-1192`.
- `coding-loop`: adds `coding-loop/FR-323`.

## Impact

- `packages/gatehouse_openspec`: a new `Gatehouse.OpenSpec.ScrDelta`;
  `Escalation`, `PersonQueue`, `ScrStatus` and `Metrics.Outcomes` read it;
  the approve trailer shape gains a `scr/<class>` rule value.
- `packages/lagrange_loop`: `Inbox.entries/2` routes by class; a promotion
  step.
- `docs/deciding-a-change-request-without-a-person.md`: the map.

## Consumers

- RESHER: change 151 (accounts and tenancy). Cost: none; its SCR is
  classified on the next read. Escape hatch: rules start in `shadow`
  (FR-1108), and a person may overrule any rule acceptance by a later SCR.
- axonn, Reelsberry: same cost; promotion is where a shared capability
  moves to the platform.

## Evidence

- RESHER change 151 stopped on 2026-11-12 on an SCR for accounts and
  tenancy, both provided by the platform.
- The SCR rework count already exists (`outcomes.ex:121`), so the rate of
  such stops is measurable before the rule turns on.

## Follow-ups

Improvements the survey found; none is built by this change.

1. `approve-small-work-by-a-standing-rule` keeps `Deferred:` at its top;
   with this change it has its first customer, so lift the deferral and
   build the rule table first (task order: that change, then 1.1 here).
2. `Approval-Rule` values are free strings (`approve.ex:308-319`). A fixed
   vocabulary (`by-name`, `outside-the-escalation-list`, `rule:<name>`,
   `scr/<class>`) checked on the approve commit would let reports group
   them.
3. The inbox decides the addressee from a string prefix
   (`inbox.ex:342`). A structured `kind:` on the task run would remove the
   parse in `runner.ex:2173`.
4. A product-side `.openspec.yaml` key for a feature's genericity
   (`generic:`) would let `mix gatehouse.openspec.status` list promotion
   candidates without reading prose.
5. The digest (`send-each-person-a-daily-digest`) could list the SCRs
   accepted by rule in the last day, so a person reviews the rule's work
   without being asked.
