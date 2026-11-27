
# SCR-001: this change's `testing/FR-295` block drops the `testing/FR-1043` exception the living spec holds

Status: accepted

## Trigger

Signature: contradiction
Criterion: `testing/FR-295`
Iterations affected: 0 (found beside the overlap scan drafted as `verification/FR-1137`)
Cost to date on this criterion: $0.00

## Current text

The living `openspec/specs/testing/spec.md` on `lane/archive-prep`,
since `stop-a-push-that-breaks-a-product` archived (commit `a3545a3f5`),
ends the requirement's paragraph with:

```markdown
A product's failure SHALL be
reported and SHALL NOT fail the push, except for a removed package that
a product still names (`testing/FR-1043`).
```

This change (in-progress, 4/4, `lane/archive-prep`) MODIFIES `testing/FR-295` with a
block written over `main`'s older text, which ends without the
exception.

## Why the loop cannot satisfy it

Archive replaces the whole requirement with the MODIFIED block, so
archiving this change silently drops the archived change's clause. It
is the same lost edit as an overlap between two open changes, against a
change that archived first. `speed-up-the-dev-loop` depends on this change and has the same gap (its SCR-001).

## Fault layer

Spec

## Proposed replacement

`specs/testing/spec.md`, the `testing/FR-295` block under `## MODIFIED
Requirements` becomes, in full:

```markdown
### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

Before a push to main, the gate SHALL build each product named in the
canary file against the Lagrange checkout being pushed. It SHALL fetch the
product's dependencies and compile it with warnings as errors, and SHALL
stop that product at the first of the two that fails. After a clean compile
it SHALL run the product's precommit gate and its test suite, each whatever
the other's result, and SHALL report each product's result with every
failed step and the Lagrange commit. A product's failure SHALL be reported
and SHALL NOT fail the push, unless the canary file declares that product
blocking, and except for a removed package that a product still names
(`testing/FR-1043`). A blocking product that fails, or that cannot be fetched, SHALL
fail the push.

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the step prints that product, the failing step and the Lagrange commit, and the push proceeds

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the step prints an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the step names both the precommit's failed check and `test`, prints the tail of each output, and the push proceeds

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched
- **THEN** the step fails, naming the product, its step and the Lagrange commit
```

## Behavior change?

**NO**

`testing/FR-1043` stays a living requirement whatever this block says;
the clause is its cross reference here. Neither this change's proposal
nor its design removes or narrows `testing/FR-1043`, so keeping the
clause keeps the living behaviour, and dropping it would be the change.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] specs/testing/spec.md (the block above)
- [ ] none of contract.yaml, tasks.md or tests

## Alternatives considered

- Leave the block and let `testing/FR-1043` stand alone. Rejected: the
  living FR-295 would then say a product's failure never fails the
  push, which `testing/FR-1043` contradicts.
- Restore the clause only in `speed-up-the-dev-loop`. Rejected: this change archives first, so the living spec would lose the clause between the two archives.

## Decision

By: person (owner), through the orchestrator under standing permissions 1, 12 and 13
Date: 2026-11-22
Rationale: Accepted as proposed. The clause is the living cross reference to `testing/FR-1043`; without it the archive of this change would leave a living `testing/FR-295` that says a product never fails the push until `run-the-product-canary-after-the-landing` archives. Applied to `specs/testing/spec.md`, the one sentence; SCR-002 of this change (Option A) is unaffected.
