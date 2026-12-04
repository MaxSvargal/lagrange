# SCR-002: cite the heavy slice's weight in the Why

Status: accepted

Recommended: accept; the Why cites the file that sets the weight it compares against.

<!-- Written by the integration's openspec.check fix on 2026-12-03. -->

## Trigger

Signature: missing citation
Criterion: the `citations` step of `mix openspec.check`: the Why cites no
file, repository or `## Evidence`
Iterations affected: none
Cost to date on this criterion: $0.00

## Current text

> The loop host 217 runs its gates, heavy runs and loop units in the owner's user manager (`user@1000.service`:
> `lagrange-runs.slice`, `heavy.slice`, `prepush.slice`).

## Why the loop cannot satisfy it

The measurements sit under the proposal's own `## Evidence`, after the Why,
and the check reads the Why alone. The Why's claim that a login slice
weighs as much as the gates rests on the weight the `loop_host` role gives
`heavy.slice`, which is in the repository.

## Fault layer

Design

## Proposed replacement

> `lagrange-runs.slice`, `heavy.slice` at `CPUWeight=1000`
> (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/heavy.slice.j2:6`), `prepush.slice`).

## Behavior change?

**NO**

Only the Why's text changes.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [x] proposal.md: the Why

## Alternatives considered

- Move `## Evidence` into design.md and name it in the Why. Rejected: a
  larger move of text the person already read.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-03
Rationale: one citation of existing code; nothing else changes.
