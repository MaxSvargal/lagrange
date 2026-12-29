# SCR-003: The wait of a light check cites two requirements this change removes

Status: accepted

Recommended: let `coding-loop/FR-673` state the load it reads and when a proof runs itself.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-673`
Iterations affected: none; found while finishing the change
Cost to date on this criterion: $0.00

## Current text

> the loop SHALL read the load as `coding-loop/FR-412` does. While a proof runs (`coding-loop/FR-413`) or a heavy run is aged (`coding-loop/FR-605`), and the load is over the bound they halve, the check SHALL NOT start

## Why the loop cannot satisfy it

This change removes `coding-loop/FR-412` and `coding-loop/FR-413`, the turn
bound. The wait of a light check stays and keeps its bound, so after the
archive its text would cite two requirements that no longer exist, and nothing
would say what a running proof is.

## Fault layer

Spec

## Proposed replacement

> the loop SHALL read the one-minute load net of steal (`coding-loop/FR-523`) and the machine's cores. While a proof runs or a heavy run is aged (`coding-loop/FR-605`), and the load is over half of `load_per_core` times the cores, the check SHALL NOT start

with the two sentences of `coding-loop/FR-413` on what a running proof is and
how it is read, and `coding-loop/FR-413/S2` as `coding-loop/FR-673/S5`.

## Behavior change?

**NO**

The bound of `coding-loop/FR-412` was `load_per_core` times the cores, and
`coding-loop/FR-413` halved it; the text now names the same half. No line of
code changes, and the test of `coding-loop/FR-413/S2` moves unchanged.

## Blast radius

contained
Capabilities affected: loop-resources

## Downstream regeneration required

- [ ] contract.yaml: a row for `coding-loop/FR-673/S5` (`person/002-contract-rows.patch`)
- [x] specs/loop-resources/spec.md
- [ ] tasks.md: none
- [x] test of `coding-loop/FR-673/S5`

## Alternatives considered

Keep `coding-loop/FR-413` for the reading alone: its title and its first
scenario are the turn bound this change removes.

## Decision

By: orchestrator (brief of lane lgtidy-1229, item 1)
Date: 2026-12-29
Rationale: Text only, the behaviour stays.
