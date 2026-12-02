# SCR-001: the requirements behind the existing extension points lack the standard's parts

Status: accepted

Recommended: amend each requirement below to state its contributors, merge, validation, tier and contract test, keeping today's behaviour, and name the product as the overriding layer where it replaces today.

## Trigger

Signature: contradiction
Criterion: platform/FR-265, platform/FR-266
Iterations affected: 2.2
Cost to date on this criterion: $0.00

## Current text

> The requirement the `id` names SHALL state who contributes, the merge, the validation and its refusal, the tier and the contract test. (`platform/FR-265`)

Task 2.2 declared these points in code, each citing the requirement that states it today:

- `Lagrange.Extension` callbacks: `platform/FR-072`, `web-shell/FR-410`, `web-shell/FR-432`, `web-shell/FR-433`, `platform/FR-224`, `platform/FR-225`, `platform/FR-229`, `platform/FR-230`, `testing/FR-920`.
- `Lagrange.Tenancy.Lifecycle.participants/0`: `platform/FR-013`.
- `LagrangeHost.Playbook.derive/7` manifest keys `roles`, `products`, `vars`, `deploy`, `packages`: `deployment/FR-095`, `deployment/FR-094`, `deployment/FR-098`, `deployment/FR-273`, `deployment/FR-405`.
- `Gatehouse.Config.get/3` key `readonly`: `verification/FR-1003`.

## Why the loop cannot satisfy it

None of these requirements names the merge order of `platform/FR-266`, the validation at read, or a contract test. Two of them state a behaviour `platform/FR-266` forbids for its merge:

- `platform/FR-013`: the product's `tenancy do participants ... end` replaces the packages' participants. Declared `:single`, which `platform/FR-266` refuses for a second contributor unless the requirement names the product as allowed to override.
- `deployment/FR-098`: "A variable two manifests set is written once, with the later manifest's value." Declared `:merge`, which `platform/FR-266` refuses on a conflicting key.

The code cannot change to match `platform/FR-266` without changing what a product sees today, and the requirements cannot be edited by an agent.

## Fault layer

Spec

The standard is new; the older requirements predate it.

## Proposed replacement

> For each requirement listed above, add one paragraph: "This is an extension point (`platform/FR-265`): contributors <list>; merge <merge> in the order of `platform/FR-266`; each contribution is validated where it is read; tier <tier>; contract test `LagrangeTestKit.ExtensionPointCase`." For `platform/FR-013` add "the product's list overrides the packages' list". For `deployment/FR-098` add "a later manifest overrides an earlier one's value for the same variable".

## Behavior change?

**NO**

The added text describes what the code does today; the two override clauses name the existing replacement as the allowed override of `platform/FR-266`.

## Blast radius

contained
Capabilities affected: platform, web-shell, deployment, test-kit, verification

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for platform/FR-267/S1

## Alternatives considered

- Change the participants and the manifest vars to refuse a second contributor. Rejected: a product that sets its own participants or a variable an extension sets would fail to boot or converge, which the product rule forbids for a defect the platform tolerates today.
- Leave the declarations out until each requirement is amended. Rejected: the catalog (`platform/FR-268`) would miss the points products use most.

## Decision

By: orchestrator (standing permission 1, no behaviour change)
Date: 2026-12-03
Rationale: Amend `platform/FR-013` and `deployment/FR-098` in this change's delta with the override clauses, keeping today's behaviour: the product's participants replace the packages', and a later manifest's variable replaces an earlier one's. The other requirements listed keep their text; their points declare `:append`, which `platform/FR-266` already allows. The `vars` declaration names the override layers.
