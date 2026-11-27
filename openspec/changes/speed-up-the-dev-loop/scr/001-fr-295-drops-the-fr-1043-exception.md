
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

This change (in-progress, 21/29, `lane/speed`) MODIFIES `testing/FR-295` with a
block written over `main`'s older text, which ends without the
exception.

## Why the loop cannot satisfy it

Archive replaces the whole requirement with the MODIFIED block, so
archiving this change silently drops the archived change's clause. It
is the same lost edit as an overlap between two open changes, against a
change that archived first. This change depends on `run-the-products-suites-in-the-canary`, whose block has the same gap (its SCR-001), and `split-the-testing-capability` carries this block's text into `gates` (its SCR-001).

## Fault layer

Spec

## Proposed replacement

`specs/testing/spec.md`, the `testing/FR-295` block under `## MODIFIED
Requirements` becomes, in full:

```markdown
### Requirement: `testing/FR-295` — the products are built at Lagrange HEAD

After a push to main lands, the pre-push hook SHALL start a background run that builds each product named in the canary file against the pushed commit. It SHALL fetch the product's dependencies and compile it with warnings as errors, and SHALL stop that product at the first of the two that fails. After a clean compile it SHALL run the product's precommit gate and its test suite, each whatever the other's result, and SHALL report each product's result with every failed step and the Lagrange commit, in its log and its ledger row. A product's failure SHALL be reported and SHALL NOT fail the push, except for a removed package that a product still names (`testing/FR-1043`). A product the canary file declares blocking SHALL instead be built before the push, by the push gate's `canary` step. A blocking product that fails, or that cannot be fetched, SHALL fail the push. A push that does not land SHALL build no product. The next push gate SHALL print the last landed commit's canary result before its first step.

#### Scenario: a broken product is reported {#testing/FR-295/S1}
- **WHEN** a framework change makes a product fail to compile
- **THEN** the run prints that product, the failing step and the Lagrange commit, and the push stays landed

#### Scenario: healthy products pass {#testing/FR-295/S2}
- **WHEN** every product compiles and passes its precommit and its test suite
- **THEN** the run prints an `ok` line per product

#### Scenario: a failed check does not hide the suite {#testing/FR-295/S3}
- **WHEN** a product's precommit fails on a check and its test suite also fails
- **THEN** the run names both the precommit's failed check and `test`, prints the tail of each output, and the push stays landed

#### Scenario: a blocking product fails the push {#testing/FR-295/S4}
- **GIVEN** the canary file declares a product `blocking: true`
- **WHEN** that product fails a step, or cannot be fetched
- **THEN** the push gate's `canary` step fails, naming the product, its step and the Lagrange commit

#### Scenario: no blocking product, no wait {#testing/FR-295/S5}
- **GIVEN** a canary file that declares no product blocking
- **WHEN** the push gate runs
- **THEN** its `canary` step builds no product and passes, printing that the products run after the push

#### Scenario: the run waits for the push to land {#testing/FR-295/S6}
- **GIVEN** a trunk push the hook has accepted, and a remote whose `main` is not yet the pushed commit
- **WHEN** the remote's `main` becomes the pushed commit
- **THEN** the run builds each product then, and when the remote never moves within its limit it builds nothing and says so

#### Scenario: the next push gate prints the last result {#testing/FR-295/S7}
- **GIVEN** a landed commit whose background canary reported a product failing
- **WHEN** a push gate starts in any worktree
- **THEN** it prints that product's line and the commit, marked `warned`, before its first step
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
- Fail the push from the background run for a removed package. Rejected: `testing/FR-1043` already refuses it before the push from the products' `mix.exs` without building, so the background run needs no part in it.

## Decision

By: person (owner), through the orchestrator under standing permissions 1, 12 and 13
Date: 2026-11-22
Rationale: Accepted with an amendment. The proposed block predates SCR-003 (accepted 2026-11-17), which withdrew the hook-started run, the printed last result and scenarios S5 to S7; restoring that block would undo SCR-003. Only the missing clause is applied: the current `testing/FR-295` block of `specs/testing/spec.md` now ends its non-blocking sentence with "except for a removed package that a product still names (`testing/FR-1043`)". Scenarios, contract and tasks are unchanged.
