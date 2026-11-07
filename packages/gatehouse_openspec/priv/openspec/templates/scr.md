# SCR-NNN: <one line, the problem — not the proposed fix>

Status: proposed

Recommended: <the answer you would give, in one line>

<!-- Written by the agent that detected the problem. Never a direct edit to
     contract.yaml, specs/, openspec/principles.md, or openspec/config.yaml.
     File to:
     openspec/changes/<change-id>/scr/NNN-slug.md -->

## Trigger

Signature: repeat-gap | ping-pong | contradiction | verify-exit-3
Criterion: <criterion id or contract path — the stable id, not the prose>
Iterations affected: <n, n, n>
Cost to date on this criterion: $<x.xx>

## Current text

> <verbatim from contract.yaml or the prose requirement>

## Why the loop cannot satisfy it

<What was attempted, and why each attempt failed *for the same reason*.
Be specific: name the readings that conflict, or the two criteria that
cannot both hold. "It didn't work" is not a diagnosis.>

## Fault layer

Code | Task | Plan | Contract | Spec | Principle

<Justify. If the layer is Code or Task, this is not an SCR — go implement.>

## Proposed replacement

> <the specific text you propose, mechanically decidable>

## Behavior change?

**YES / NO**

<If YES: a human must decide. If NO: state precisely why the observable
behavior is identical under both the old and new wording. "Clarification"
that changes what the system does is a requirement change — say so.>

## Blast radius

contained | coupled | critical
Capabilities affected: <list>

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for <criterion ids>

## Alternatives considered

<At least one, with why it was rejected. If you cannot name an alternative,
you have not understood the problem well enough to escalate it.>

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By:
Date:
Rationale:
