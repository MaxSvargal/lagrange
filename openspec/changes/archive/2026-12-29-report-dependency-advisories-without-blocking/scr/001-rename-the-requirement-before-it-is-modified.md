# SCR-001: the delta modifies a title the living spec does not hold

Status: accepted

Recommended: accept; rename the requirement first and keep the title of S1.

## Trigger

Signature: contradiction
Criterion: `testing/FR-297`
Iterations affected: 0 (found while archiving the backlog, 2026-12-29)
Cost to date on this criterion: $0.00

## Current text

> ### Requirement: `testing/FR-297` — dependency advisories are reported against an accepted list, under MODIFIED, with S1 titled "a new advisory is reported"

## Why the loop cannot satisfy it

The living requirement says "gated against an accepted list" and its S1 is titled "a new advisory fails". `openspec archive` matches a MODIFIED block by its title, and strict validation refuses one that omits a living scenario title.

## Fault layer

Spec

## Proposed replacement

> A RENAMED block from "gated" to "reported" before the MODIFIED block, and S1 under its living title.

## Behavior change?

**NO**

Only titles change; S1 still says the step passes and reports the advisory.

## Blast radius

local
Capabilities affected: testing

## Decision

By: orchestrator as the person (standing grant 1)
Date: 2026-12-29
Rationale: The archive needs the living titles; the scenario body, not its title, states the approved behaviour. `split-the-testing-capability`, which moves the requirement to `gates`, carries the new title and text.
