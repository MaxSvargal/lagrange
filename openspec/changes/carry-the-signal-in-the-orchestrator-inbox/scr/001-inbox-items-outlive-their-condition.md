# SCR-001: open inbox items outlive the condition they describe

Status: accepted

Recommended: accept both clauses as written below; the code and tests of tasks 1.6 and 1.7 already hold them.

## Trigger

Signature: repeat-gap
Criterion: coding-loop/FR-1960, coding-loop/FR-10303
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> `coding-loop/FR-1960`: The checker SHALL raise an alert and run its heal when: [...] a build or test runs on the agents host;

> `coding-loop/FR-10303`: Each health pass SHALL close, in one update, every open `wait`, `notice` and `run_ended` item opened more than 48 hours before, with `closed_as` `expired`.

## Why the loop cannot satisfy it

Where the agents host is itself a configured check host, a build there is expected, yet FR-1960 makes it an alert. `hold:overdue`, `raised` and `failed` items have no rule that closes them once their condition is over, so measured on 2026-12-24 about 2,900 items stood open and real questions drowned.

## Fault layer

Spec. The code followed the text.

## Proposed replacement

> FR-1960, second clause: a build or test runs on the agents host, unless the agents host is itself a configured check host; the alert's act names the configured check hosts.

> FR-10303, added: Each health pass SHALL also close, with `closed_as` `cleared`, every open undecided item not addressed to the person that is: a `hold:overdue` item whose hold is lifted; a `raised` item no run waits on; a `failed` item of a checkout of the pass's repository whose change is archived at `HEAD`.

## Behavior change?

**YES**

Items that stayed open now close, and a self check host raises no build alert.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (tasks 1.6 and 1.7 are written)
- [ ] tests for coding-loop/FR-1960 and coding-loop/FR-10303 (written)

## Alternatives considered

Expiring these kinds by age, as FR-10303 does for `wait`: rejected, it closes items whose condition still holds.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained Lagrange SCRs)
Date: 2026-12-24
Rationale: Only undecided items whose condition is measurably over are closed, never the person's, so real questions stand out and none is lost.
