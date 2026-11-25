# SCR-002: coding-loop/FR-795 covers a repository no steward retries, and tasks 2.1 and 2.2 wait for coding-loop/FR-620

Status: accepted

Recommended: accept; the watch acts on a moved base whenever the steward retries nothing for the repository, and tasks 2.1 and 2.2 stay open until `pass-every-repository-the-steward-policy-names` lands.

<!-- Written by a lane agent implementing task 3.1. -->

## Trigger

Signature: gap
Criterion: `coding-loop/FR-795`, tasks 2.1 and 2.2
Iterations affected: 1 (lane/retryfix-1125)
Cost to date on this criterion: $0.00

## Current text

> It SHALL start the change when a `retry` decision is recorded for its run, and, when the steward is held or at its cap, once the base moved past the base commit recorded at the park, closing the run's ask as `withdrawn` with the reason `retried on a moved base`.

Task 2.1: "After 1.1 and `coding-loop/FR-620`, write `coding-loop/FR-793/S1` to `S3` first ..."

## Why the loop cannot satisfy it well

`coding-loop/FR-620` has 0 of 8 tasks built on main 61469e52a, so task 2.1 cannot start, and task 2.2 bounds the retries task 2.1 makes. Until they land `Lagrange.Loop.Steward.Policy` refuses the action `retry`, so no policy retries any repository, held or not. Read strictly, FR-795 then starts nothing for a repository whose steward is not held, which is every repository today: the 20 RESHER parks of 2026-11-23 would go on standing.

A second gap: "tries left" counts per run, and a change the watch starts again has a new loop and a new run, so a count kept by run id never ends.

## Proposed text

> It SHALL start the change when a `retry` decision is recorded for its run, and, when the steward is held, is at its cap, or holds no `retry` entry for the repository, once the base moved past the base commit recorded at the park, closing the run's ask as `withdrawn` with the reason `retried on a moved base`. The watch SHALL count these retries by change and task.

Task 2.2 gains: "and read the day's cap in `Lagrange.Loop.MachineParks` (`steward_retries?/2`), where the watch decides that the steward retries nothing".

## Interim

`Lagrange.Loop.MachineParks` acts as the proposed text says: it starts the change when the steward is held, its policy does not read, or the policy holds no `retry` entry for the repository. The cap is the part left to task 2.2, which adds it.

## Decision

By: person
Date: 2026-11-25
Rationale: accepted as proposed; until coding-loop/FR-620 lands no policy holds a `retry` entry, so a strict FR-795 would start nothing for a steward that is not held.
