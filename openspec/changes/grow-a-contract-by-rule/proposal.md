## Why

On 2026-11-12 RESHER change 151 filed a spec change request because its
contract needed resources, accounts and tenancy, that its proposal did not
name. The loop parked the task and waited on a person, although the
platform already provides both. Three code paths make that stop certain:

- `Gatehouse.OpenSpec.Escalation.widened/2`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex:61-86`)
  reports every resource or app a proposed contract names beyond its
  proposal as the person's to decide, whatever the resource is.
- `Lagrange.Loop.Inbox.entries/2`
  (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:118-119`) addresses
  every waiting ask that starts "change request filed:" to the person, with
  no look at what the request changes.
- `Gatehouse.OpenSpec.PersonQueue` lists every open SCR
  (`person_queue.ex:109-141`, `open_scr?/2`), and an accepted SCR is a
  `Status:` word with a `## Decision` section by a named actor
  (`scr.ex:23-24`, `scr_status.ex:121`). Nothing records why a request was
  small enough to accept by rule.

Two growths are common and safe, and a third is common and worth keeping:
a contract that adds resources the platform already provides, a contract
that adds resources a dependency change already declares, and a capability
a product built that has no product noun and that a second product wants.
Today the first two wait on a person and the third stays in the product.

## What Changes

- **A contract delta classifier.** A change request that only adds
  resources is classified `generic-extension` when each added resource is
  provided by a platform package or declared by a change in `depends_on`
  (directly or through `infer-dependencies-from-contracts`). It is
  `person-only` when it touches money, a tenant's isolation rules,
  security or data loss, or removes or reshapes a resource, whatever else
  it holds. Everything else is `ordinary`.
- **A rule decision.** For `generic-extension` the orchestrator may accept
  the SCR itself, and the acceptance records the classification and the
  rule's reason. The SCR leaves the person queue. `person-only` and
  `ordinary` stay where they are.
- **The evidence lives in the SCR file.** The SCR holds a `## Delta`
  section with `Classification:`, `Rule:` and `Evidence:` lines, and the
  `## Decision` section names the outcome. A rule acceptance with no such
  section is a finding.
- **A promotion path.** When a change's artifacts show a capability with
  no product noun that a second product uses or wants, the loop drafts a
  platform change that moves it into a Lagrange package, and adds that
  draft to the product change's `depends_on`.
- **A metric.** The report counts person stops avoided: SCRs accepted by
  rule, by classification, beside the SCRs that reached the person.

## Non-Goals

- Deciding what is generic by taste. The classifier reads only the
  contract, the proposal, the platform's declared resources and
  `depends_on`; a doubt is `ordinary`, which goes to the person as today.
- Weakening `Escalation`: an approval of a change whose contract names an
  undeclared resource still waits on a person unless the SCR classified
  it `generic-extension`.
- Editing an approved `contract.yaml`. Growth is a proposed contract plus
  an SCR, as today.
- Moving code between repositories. Promotion drafts the change; an
  ordinary lane implements it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds three requirements (the classifier, the rule
  decision with its evidence, the metric).
- `coding-loop`: adds one requirement (the promotion draft).

## Impact

- `packages/gatehouse_openspec`: a new `Gatehouse.OpenSpec.ScrDelta`;
  `Escalation`, `PersonQueue` and `Scr` read it; `Metrics.Outcomes`
  counts it (`metrics/outcomes.ex:112-123` counts SCR rework today).
- `packages/lagrange_loop`: `Inbox.entries/2` addresses a
  `generic-extension` ask to the orchestrator; a promotion step drafts the
  platform change.

## Consumers

- RESHER: change 151 (accounts and tenancy). Cost: none; its SCR is
  classified on the next read. Escape hatch: a person may overrule any
  rule acceptance by a later SCR.
- axonn, Reelsberry: same cost; promotion is where a shared capability
  moves to the platform. Escape hatch: the promotion draft is a draft a
  person approves like any other.
