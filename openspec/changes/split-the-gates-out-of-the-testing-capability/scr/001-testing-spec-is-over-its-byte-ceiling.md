# SCR-001: the testing spec is 160060 bytes, over its ceiling of 160000

Status: rejected
Decision: rejected, superseded by `split-the-testing-capability` (orchestrator, 2026-11-06); see `## Decision`.

Recommended: split the testing capability through this draft change (gates out of testing); do not raise the ceiling.

## Trigger

Signature: repeat-gap
Criterion: the `bytes:` ceiling row of the testing spec (160000)

## Current text

> the testing spec 160000

## Why the loop cannot satisfy it

Each archived change that adds a testing requirement grows the file, the next archive fails the bytes check, and the ceiling file is read-only to agents.

## Fault layer

Spec

The capability holds two subjects: the gate runner and its steps, and how tests are written and graded.

## Proposed replacement

> A change moves the gate requirements (the steps `mix precommit` and `mix prepush` run, their budgets and their tables) into a `gates` capability, keeping every requirement id, and sets both ceiling rows to the moved sizes.

## Behavior change?

**NO**

Requirements move with their ids and text; no check or test changes what it grades.

## Blast radius

coupled
Capabilities affected: testing, gates (new)

## Alternatives considered

- Raise the ceiling to 170000. Rejected: the ceiling keeps one spec readable in one sitting, and the next rise follows the next archive.

## Decision

By: orchestrator
Date: 2026-11-06
Status: rejected

Rationale: superseded by `split-the-testing-capability`, which splits the
testing capability by subject and keeps every id, and which the owner
decided in place of raising the row. This draft proposes the same split
under another name.
