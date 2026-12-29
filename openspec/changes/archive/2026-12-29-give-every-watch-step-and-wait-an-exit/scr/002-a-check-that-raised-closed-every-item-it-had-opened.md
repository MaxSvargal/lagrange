# SCR-002: A check that raised closed every item it had opened

Status: accepted

Recommended: accept; a pass closes an item only when the check that found it ran and no longer finds it.

## Trigger

Signature: underspecified
Criterion: `coding-loop/FR-10325`, `coding-loop/FR-10325/S1`
Iterations affected: 0 (found on the loop host, 2026-12-29)
Cost to date on this criterion: not measured

## Current text

> The health pass SHALL run each check so that a raise in it is one critical
> finding `health-check:NAME` naming the check, and every other check SHALL
> still run.

## Why the loop cannot satisfy it

The text says nothing of the items the raised check had opened, and the pass
read "no finding" as "gone". MEASURED 2026-12-29 on host 178: the pass of
06:48 MSK ran while the after-landing step built its code anew, 19 checks
raised (`module ... is not available`), and it closed about 200 open items,
71 of them failed units. The pass of 06:51 opened the failed units again with
new ids, so ages, seen marks and answers were lost and each was sent as new.

## Fault layer

Spec

## Proposed replacement

> The health pass SHALL run each check so that a raise in it is one critical
> finding `health-check:NAME` naming the check, and every other check SHALL
> still run. A pass SHALL NOT close an item a raised check found before: it
> stays open until that check runs and no longer finds it. While any check
> raised, an item whose finding check is not recorded SHALL stay open too.

## Behavior change?

**YES**

An alert no longer closes because the check that made it could not run.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (no change: S1 has its row)
- [x] specs/coding-loop/spec.md
- [x] tasks.md (regenerate, do not hand-patch)
- [x] tests for `coding-loop/FR-10325/S1`

## Alternatives considered

- Close nothing while any check raises: one check that always raises would keep every other alert open for good.
- Run the pass from a prebuilt tree only: it ends this cause (`run-each-steward-pass-on-a-prebuilt-tree`) and leaves any other raise closing items.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: standing grant 12 (a contained Lagrange SCR); the inbox must not lose what a broken check cannot see
