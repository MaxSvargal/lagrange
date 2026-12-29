# SCR-006: monitoring-console/FR-007 asks for a sign-in the console no longer has

Status: accepted

Covers: contract.yaml#monitoring-console/FR-007/S1

## Trigger

Signature: contradiction
Criterion: `monitoring-console/FR-007/S1`
Iterations affected: tasks 2.1 and 4.1 of this change
Cost to date on this criterion: not measured

## Current text

> The console SHALL let only a platform operator sign in and SHALL refuse every page to anyone else.

## Why the loop cannot satisfy it

`drop-the-console-accounts-behind-the-host-basic-auth` removed the sign-in, its tables and the `console` role after this change was built, and replaced the requirement with `monitoring-console/FR-032`. Archiving this change with `FR-007` in it would put back a rule the code and `FR-032` contradict.

## Fault layer

Spec

## Proposed replacement

`monitoring-console/FR-007` leaves this change. `FR-032` holds the rule, its second half (the console adds no machine) included.

## Decision

By: orchestrator, under items 1, 12 and 13 of the owner's standing permissions
Date: 2026-12-29
Rationale: the owner approved the change that removed the sign-in; this one only stops asking for it.
