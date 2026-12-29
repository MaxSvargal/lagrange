# SCR-001: the living spec still asks for the locks the owner had removed

Status: accepted

Recommended: accept; approve and archive this change, which removes `coding-loop/FR-402` and rewrites `coding-loop/FR-403`.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-402/S1`, `S2`, `S3`; `coding-loop/FR-403/S1`, `S2`
Iterations affected: every full `mix openspec.check` on main since 551b18e7d31 (2026-12-22)
Cost to date on this criterion: not measured

## Current text

`coding-loop/FR-402`: "`Lagrange.Loop.Locks` SHALL derive a change's claim from its files". `coding-loop/FR-403`: every start path SHALL "refuse a start whose claim conflicts with a live claim".

## Why the loop cannot satisfy it

551b18e7d31 removed the derivation and its tests on the owner's word of 2026-12-22, while this change stayed a draft. No code derives a lock, so no true test can carry the three scenarios of `coding-loop/FR-402`, and the check of scenario links names them. The tests tagged `coding-loop/FR-403/S1` and `S2` assert this draft's text, the opposite of the living one.

## Fault layer

Spec

## Proposed replacement

This change's delta. Its `coding-loop/FR-403` now also keeps S3 (a lapsed claim does not refuse), which still holds and has a test in `claim_check_test.exs`.

## Behavior change?

**NO**

The code has behaved this way since 551b18e7d31.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md of this change: S3 of `coding-loop/FR-403`
- [ ] openspec/specs/coding-loop/spec.md, by the archive

## Alternatives considered

- Bring the locks back: rejected, the owner had them removed.
- Tag a test that does not prove the scenario, or record the three as unlinked in a baseline: rejected, both hide the contradiction.

## Decision

By: orchestrator (standing permission 12)
Date: 2026-12-29
Rationale: the owner had the locks removed on 2026-12-22 and the code has behaved so since 551b18e7d31. The living text is what is wrong; this change corrects it when it is archived.
