# SCR-002: a file with no record has its module closure, and a row stays while a source gives a part

Status: accepted

Recommended: accept; the narrow text let a test be left out in silence.

## Trigger

Signature: contradiction
Criterion: `testing/FR-12205`, `testing/FR-12206`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-12205`, first sentence:

> A source file with no usable compiler record SHALL take the module-level links
> of `testing/FR-001` for that file alone, and every other file SHALL keep its
> function-level links.

specs/testing/spec.md, `testing/FR-12206`, last sentence:

> A recorded link that another source gives SHALL be printed as one to delete.

## Why the loop cannot satisfy it

It can, and tests are then left out. The module links of one file end at the
first link, and what the file's macros write is in no other file's links.
MEASURED 2026-12-30: with the records of 16 files of `lagrange_admin_kit`
hidden, 2080 calls were outside the closure of the test that made them; with
the file's whole module closure 10 are, and the module graph lacks the same 10.

A recorded row links all of a module. A source that gives one function of it
does not stand in for the row: 20 calls of `lagrange_engine` were lost so.

## Fault layer

Spec. Both sentences hold for one link and not for what lies behind it.

## Proposed replacement

> A source file with no usable compiler record SHALL reach every file of its
> module closure of `testing/FR-001`, and every other file SHALL keep its
> function-level links.

> A recorded link SHALL be printed as one to delete when another source gives
> all of its module.

## Behavior change?

**YES.** More tests are selected for a file with no record, and fewer rows are
printed as ones to delete.

## Blast radius

contained. Capabilities affected: testing.

## Downstream regeneration required

- [x] contract.yaml: none; the scenario ids and tests are unchanged
- [x] specs/testing/spec.md: the two sentences
- [x] design.md: D5; proposal.md: the line on a file with no record
- [x] tasks.md: none; 2.1 and 3.1 hold the corrections and the figures

## Alternatives considered

- Select every test of the package for a file with no record. It costs more
  than the module graph does today and still lacks the 10 calls in other
  packages.

## Decision

By: orchestrator (standing permissions item 12, a contained change of the platform)
Date: 2026-12-30
Rationale: a file the compiler record lacks must never select less than the module graph does.
