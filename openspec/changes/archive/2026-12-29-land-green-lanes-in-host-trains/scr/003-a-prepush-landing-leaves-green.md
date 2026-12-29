# SCR-003: coding-loop/FR-600/S1 moves green with the landing, the host's check moves it now

Status: accepted

Covers: contract.yaml#coding-loop/FR-600/S1

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-600/S1`
Iterations affected: task 3.1 of this change
Cost to date on this criterion: not measured

## Current text

> **THEN** the remote's `main` and `green` both name the merge

## Why the loop cannot satisfy it

The check of `main` became asynchronous after this change was built (`replace-prepush-with-an-async-mix-check`, commit a998565fbb): no landing waits on it, and the host's check moves `green`. The test of S1 was changed there to "a prepush landing leaves green to the host's check".

## Fault layer

Spec

## Proposed replacement

A landing pushes `main` alone whatever its finish gate, and S1 says `green` is where it was.

## Decision

By: orchestrator, under items 1 and 12 of the owner's standing permissions
Date: 2026-12-29
Rationale: the owner made the check of main asynchronous on 2026-12-10 (item 29); the text is corrected to what the code and its test do.
