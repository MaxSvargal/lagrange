# SCR-001: the Why names the file it speaks of

Status: accepted

Recommended: accept; the reader finds the script at once.

## Trigger

Signature: `mix openspec.check` refuses the plan's text
Criterion: `deployment/FR-12303`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> The mix of the host then started it

## Why the loop cannot satisfy it

The step `citations` asks the Why of each proposal for a file, a repository or an evidence section, and this one has none.

## Fault layer

Plan. No requirement of this change is wrong.

## Proposed replacement

> The mix of the host (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:127`) then started it

## Behavior change?

**NO**. No obligation or task changes.

## Blast radius

isolated. Capabilities affected: none.

## Downstream regeneration required

- [x] proposal.md
- [x] contract.yaml and tasks.md: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The words change, what the change promises does not. The check of the whole tree is green again.
