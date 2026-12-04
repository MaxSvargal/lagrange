# SCR-001: pin the `runner.ex` citations to the tree the proposal measured

Status: accepted

Recommended: accept; the citations resolve again and say what the proposal measured, with no change to any task.

<!-- Written by the integration's openspec.check fix on 2026-12-03. -->

## Trigger

Signature: stale link
Criterion: the `citations` step of `mix openspec.check`: five of the seven
ranges in the Why end past the end of `packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex`, which this change cut from
1,469 lines to 737
Iterations affected: none; the tasks are done and unchanged
Cost to date on this criterion: $0.00

## Current text

proposal.md, Why: seven citations of the form
`packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:167-560`, one for each block the runner held
(`167-560`, `562-650`, `793-871`, `873-1007`, `1009-1192`, `1194-1330`,
`1332-1469`).

## Why the loop cannot satisfy it

The proposal measured the runner at 6345534da1, where `perform/1` starts
at 167, `submitted` at 562, `compensable/1` at 793, `start_map` at 873,
`check` at 1009, `start_child` at 1194, `record!` at 1332 and the file ends
at 1469. Its own tasks moved those blocks into
`Lagrange.Engine.Flow.Runner.{Jobs, Compensation, Map, Waits, Detached, Record}`,
so the local path now has 737 lines and the ranges point past its end or
at other code.

## Fault layer

Design

## Proposed replacement

Each citation becomes a remote citation of the measured tree, its range
end kept beside it: `lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:167` to `:560`, and the
same for the other six.

## Behavior change?

**NO**

Only citation text changes.

## Blast radius

contained
Capabilities affected: none

## Downstream regeneration required

- [x] proposal.md: the seven citations in the Why

## Alternatives considered

- Cite the new modules. Rejected: the Why describes the file before the
  change, and the new modules would make it describe the result.

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-03
Rationale: the citations name the tree the proposal measured; no task changes.
