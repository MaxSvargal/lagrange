# SCR-002: the probe grant leaves the kernel's sudoers template

Status: proposed

Recommended: accept: restate `deployment/FR-319` and `deployment/FR-1515/S1` so the probe start is granted only through lagrange_hosting's `cutover:` declaration; behaviour NO for any product with hosting.

Covers: openspec/changes/let-extensions-extend-the-host/tasks.md#1.2

## Trigger

Signature: spec-conflict
Criterion: `deployment/FR-277/S1`
Iterations affected: 1 (lane 1, 2026-12-03)

## Current text

`deployment/FR-277/S1` (this change): "it grants `systemctl start <product>-probe@a.service` and `@b.service` to the cutover account, and a product without hosting gets neither line".

`deployment/FR-319/S1` (approved): "**GIVEN** the cutover sudoers file rendered for a product ... **THEN** it grants `/usr/bin/systemctl start <product>-probe@a.service` and `/usr/bin/systemctl start <product>-probe@b.service`".

`deployment/FR-1515/S1` (approved): "the unit operations are exactly the list `release.sh` runs"; its test lists the probe start for a product rendered from the kernel's defaults alone.

## Why the lane cannot satisfy it

`accounts/templates/cutover.sudoers.j2` hard-codes the probe start for every product, and `cutover_sudoers_test.exs` (FR-319/S1) and `cutover_unit_operations_test.exs` (FR-1515/S1) assert it with no extension registered. Dropping the hard-coded line meets FR-277/S1 and breaks both approved scenarios; keeping it meets them and breaks FR-277/S1's second half. The lane kept the line and added the declaration, so the grant is rendered once either way.

## Fault layer

Spec

## Proposed replacement

`deployment/FR-319`: "The cutover account's sudoers file SHALL grant `systemctl start <product>-probe@<slot>.service` for each release slot when lagrange_hosting is registered, from its `cutover:` declaration (`deployment/FR-277`), because `release.sh` starts that unit through `sudo -n` before it switches slots, and only hosting installs it." Scenario S1 GIVEN: "the cutover sudoers file rendered for a product with lagrange_hosting registered".

`deployment/FR-1515/S1` THEN: "the unit operations are exactly the list `release.sh` runs without an extension, plus the operations the registered manifests declare, none holding `*` or `ALL`". Its test drops the two probe lines from the kernel-only list.

Downstream: delete `'start ' ~ p ~ '-probe@' ~ slot ~ '.service'` from the template's slot list, pass hosting's declaration in FR-319/S1's render, and add the "product without hosting" refute to FR-277/S1's test.

## Behavior change?

**NO** for a product with hosting: the same two lines are granted. A product without hosting loses a grant for a unit it never has (`release.sh probe_sandbox` skips an absent unit).

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/ (MODIFIED FR-319, FR-1515)
- [ ] tasks.md
- [ ] tests (FR-319/S1, FR-1515/S1, FR-277/S1)

## Alternatives considered

- Keep the hard-coded line and drop the second half of FR-277/S1. Rejected: lagrange_host keeps naming a package's unit, against `deployment/FR-276`.

## Decision

By:
Date:
Rationale:
