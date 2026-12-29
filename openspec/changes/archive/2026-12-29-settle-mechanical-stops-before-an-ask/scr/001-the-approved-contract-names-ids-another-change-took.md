# SCR-001: the approved contract names the ids of before the renumbering

Recommended: accept the renumbered contract; behaviour NO.
Covers: contract.yaml#coding-loop/FR-1933/S1
Covers: contract.yaml#coding-loop/FR-1933/S2
Covers: contract.yaml#coding-loop/FR-1933/S3
Covers: contract.yaml#coding-loop/FR-1934/S1
Covers: contract.yaml#coding-loop/FR-1935/S1
Covers: contract.yaml#coding-loop/FR-1935/S2

Status: accepted

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-1941`, `coding-loop/FR-1942`, `coding-loop/FR-1943`

## Current text

> `contract.yaml` lists `coding-loop/FR-1933`, `FR-1934` and `FR-1935`

## Why the loop cannot satisfy it

The change was renumbered: its delta, its tasks and the tags of `settle_mechanical_stops_test.exs` name `coding-loop/FR-1941` to `FR-1943`. No requirement and no test holds the old ids in this capability, so the contract names nothing.

## Fault layer

Contract

## Proposed replacement

`proposed/contract.yaml`: the same six scenarios, test file and app under the new ids.

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: coding-loop

## Decision

By: orchestrator as the person (standing grant 1)
Date: 2026-12-29
Rationale: Each dropped row returns under its new id with the same test, so no check is lost.
