# SCR-001: A dependency lane runs no full proof

Status: accepted

Recommended: replace "run the lane's precommit and prepush" with "run the lane's precommit" in `coding-loop/FR-804`.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-804`
Iterations affected: `replace-prepush-with-an-async-mix-check` task 3.3
Cost to date on this criterion: not measured

## Current text

> open that lane from the base tip, apply the bump [...] commit it and run the lane's
> precommit and prepush. It SHALL push every lane it committed to the server.

## Why the loop cannot satisfy it

The owner ruled that the full proof never holds a landing and is an asynchronous host check (2026-12-10, 2026-12-12, 2026-12-13, quoted in `replace-prepush-with-an-async-mix-check/proposal.md`), and that change removes `mix prepush`. A dependency lane that runs it before its push waits on the full proof, and the command no longer exists.

## Fault layer

Spec

The requirement predates the owner's rule.

## Proposed replacement

a) `coding-loop/FR-804`: "commit it and run the lane's precommit". The host's check (`deployment/FR-295`) proves the bump after it lands; a red one is bisected to its lane (`deployment/FR-9181`). Intended behaviour changes: yes, the lane no longer runs the full proof. Scenario `coding-loop/FR-804/S2` names the precommit as the failing step.

b) Keep the prepush step and run `mix check` in the lane: contradicts the owner's rule.

Recommendation: a).

## Decision

By: orchestrator, under grant 13 of 2026-11-14
Date: 2026-12-24
Rationale: Option a). The owner ruled on 2026-12-10 that prepush is asynchronous and holds nothing.
