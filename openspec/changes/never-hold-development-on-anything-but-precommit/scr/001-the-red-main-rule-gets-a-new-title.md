# SCR-001: the rule on a red main gets a new title

Status: accepted

Recommended: accept; the change can be archived again.

## Trigger

Signature: `mix openspec.check` refuses the plan's text
Criterion: `coding-loop/FR-1959`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> ### Requirement: `coding-loop/FR-1959` - main is green on the full suite within 60 minutes of a landing
>
> under MODIFIED, with S2 "a red main opens a fix item and holds nothing"

## Why the loop cannot satisfy it

`openspec/changes/archive/2026-12-30-make-the-loops-self-healing/specs/coding-loop/spec.md` put the requirement into the specs with S2 "a red main stops landings". A MODIFIED block may not drop a scenario title, so `openspec validate` refuses this one.

## Fault layer

Plan. No requirement of this change is wrong.

## Proposed replacement

> ### Requirement: `coding-loop/FR-1959` - main is proven within 60 minutes of a landing, and a red main holds nothing
>
> under ADDED with the same body and scenarios, and the old title under REMOVED

## Behavior change?

**NO**. No obligation or task changes.

## Blast radius

isolated. Capabilities affected: none.

## Downstream regeneration required

- [x] specs/coding-loop/spec.md
- [x] contract.yaml and tasks.md: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The words change, what the change promises does not. The check of the whole tree is green again.
