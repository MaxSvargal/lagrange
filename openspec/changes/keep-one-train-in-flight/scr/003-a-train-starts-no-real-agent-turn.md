# SCR-003: a train starts no real agent turn

Status: accepted

Recommended: accept; a train runs its approvals and its prepush, and no rehearsal (`coding-loop/FR-1972` of `take-real-agent-turns-off-the-landing-path`).

## Trigger

Signature: owner decision
Criterion: `coding-loop/FR-852` (its `--rehearse` and rehearsal), `coding-loop/FR-870`, tasks 3.2, 3.5 and 3.6
Iterations affected: train286-1130, held 3 h on 2026-11-30 at "coder session started"
Cost to date on this criterion: every Lagrange train stopped while dev1's account was at its weekly limit

## Current text

`coding-loop/FR-852`: a formed train runs "one rehearsal of the set of `coding-loop/FR-870` on the merged train branch, and only then its prepush". `coding-loop/FR-870`: a train computes its rehearsal set on its merged tree.

## Why the loop cannot satisfy it

The owner, 2026-11-30: a check that needs a real LLM runs apart and is off by default; a train is a gate and starts none. A rehearsal waits on an agent account the train does not control.

## Fault layer

Spec

## Proposed replacement

FR-852 drops `--rehearse`, the rehearsal and its S4; S1 drops the rehearsal from its THEN. FR-870 is removed. Tasks 3.5 and 3.6 are dropped; task 3.2 covers S1 to S3.

## Behavior change?

Yes: a train goes from its approvals straight to its prepush.

## Blast radius

The land queue of `mix gatehouse.land` (not built yet) and dev2's trainq, whose set is empty at once.

## Downstream regeneration required

Contract rows FR-852/S4 and FR-870/S1 to S4 are removed.

## Decision

By: person (owner, standing permission 13)
Date: 2026-11-30
Rationale: accepted as recommended on the owner's order of 2026-11-30; a train is a gate and starts no real agent turn, so it goes from its approvals straight to its prepush.
