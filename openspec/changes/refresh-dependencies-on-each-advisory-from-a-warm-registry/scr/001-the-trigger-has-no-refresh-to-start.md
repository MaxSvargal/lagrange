# SCR-001: the trigger of FR-577 has no refresh command to start

Recommended: accept option (a); behaviour NO.

Status: accepted
Covers: openspec/changes/refresh-dependencies-on-each-advisory-from-a-warm-registry/design.md

## Trigger

Signature: design-gap
Criterion: `coding-loop/FR-577`
Iterations affected: 0 (found on 2026-11-24 by the lane lgpins-1124 before task 1.1 was written)
Cost to date on this criterion: $0.00

## Current text

> **D1. Trigger by event.** The watch reads `deps_base_finding` events
> and the base's `deps.audit` verdict each tick and starts the refresh
> for the repository once per package and advisory.

and, under Open Questions:

> `catch-dependency-drift-on-main-each-night` is not on main, so it is not
> in `depends_on`. Should this change wait for it? Recommended: yes for
> `coding-loop/FR-577`, which starts that command;

## Why the loop cannot satisfy it

On origin/main of 2026-11-24 neither producer nor consumer of the trigger
exists. `catch-dependency-drift-on-main-each-night` is approved with 0 of
7 tasks done, so no refresh command exists for the watch to start, and
`report-a-base-advisory-as-a-base-finding` is approved with 0 of 3 tasks
done, so no `deps_base_finding` event is ever written
(`git grep deps_base_finding -- packages` finds nothing). Task 1.1 would
have to invent the command's name, arguments and lane shape, which belong
to the drift change.

## Fault layer

Design

The open question was left open at approval, and `depends_on` does not
name the two changes the trigger needs.

## Proposed replacement

(a) Add to `.openspec.yaml`:

> depends_on: [catch-dependency-drift-on-main-each-night, report-a-base-advisory-as-a-base-finding]

and answer the open question: "Yes. Task 1.1 waits for both; task 2.1
(`deployment/FR-432`) stands alone and lands first."

(b) Keep `depends_on` as it is and let task 1.1 define a stand-in command
the drift change later replaces. Rejected: two owners of one command.

## Behavior change?

**NO**

Ordering only. `coding-loop/FR-577` is unchanged.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md
- [x] design.md (the open question's answer)
- [x] .openspec.yaml (`depends_on`)

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: option (a) as recommended; `.openspec.yaml` names both changes in `depends_on`, task 1.1 waits for both, task 2.1 (`deployment/FR-432`) stands alone and lands first, and the design's open question gets that answer by the patch `lgasks-1203-refresh-dependencies-on-each-advisory-from-a-warm-registry.patch`. Reason: the refresh command keeps one owner, and the warm cache reaches people first.
