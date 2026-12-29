# SCR-003: coding-loop/FR-608 describes a selector that no longer exists

Status: accepted

Covers: contract.yaml#coding-loop/FR-608/S1
Covers: contract.yaml#coding-loop/FR-608/S2

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-608/S1`, `coding-loop/FR-608/S2`
Iterations affected: task 4.1 of this change
Cost to date on this criterion: not measured

## Current text

> In the workspace, `mix lagrange.loop rehearse --stale` SHALL select, besides the changes of `coding-loop/FR-389`, every open change that is not a draft and has no `rehearsal.txt`

## Why the loop cannot satisfy it

`take-real-agent-turns-off-the-landing-path` (commit 0e4845f1ad, the owner's order of 2026-11-30) removed the `loop.rehearsal` step, `ops/lib/loop_rehearsal.ex` and its test, after task 4.1 had landed. No gate selects changes to rehearse any more; a person rehearses one named change.

## Fault layer

Spec

## Proposed replacement

Drop `coding-loop/FR-608` with S1 and S2 from this change. The other four parts stand.

## Decision

By: orchestrator, under items 1 and 12 of the owner's standing permissions
Date: 2026-12-29
Rationale: the later approved change removed the behaviour, so archiving FR-608 would put a rule into the living specs that no code keeps.
