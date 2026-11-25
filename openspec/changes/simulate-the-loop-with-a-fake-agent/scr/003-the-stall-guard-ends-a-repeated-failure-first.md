# SCR-003: `coding-loop/FR-307/S2` expects the spend breaker, the stall guard ends the run first

Status: accepted

Recommended: accept; S2 holds the token bound and asserts the change is stopped, by its stall or by its spend breaker, with no second loop; task 3.2's fault becomes the stall guard turned off.

<!-- Written by lane simfix-1125 while building task 3.2. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-307/S2`; task 3.2
Iterations affected: 1 (lane/simfix-1125, task 3.2)
Cost to date on this criterion: $0.00

## Current text

> - **GIVEN** change C whose task 1.1 fails the same check finding in every turn
> - **WHEN** the watch ticks twenty times
> - **THEN** C has at most one live loop after every tick, C is held by its spend breaker, and the coder reported at most `change_spend` × `session_tokens` plus one session's tokens

Task 3.2: "Fault-injection plan: make `Lagrange.Loop.Spend` never place the hold (`coding-loop/FR-282` undone); S2 fails on its token bound."

## Why the loop cannot satisfy it

The runner stalls a task whose one finding failed three times (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2141`, `thrice`), and the watch starts no new loop for a change whose loop ended stalled, also when the person moves `main` between ticks. MEASURED 2026-11-25 on lane simfix-1125, world of `Lagrange.Loop.Test.World` with `change_spend: 2`, every coder turn 60000 input and 1000 output tokens writing a new `RED` line: tick 1 ended the one loop `stalled` ("one finding failed three times: {\"lib/c.ex\", \"RED marker\"}") after three turns, 183000 tokens; ticks 2 to 20 started nothing; no hold was placed. The same with a person's commit pushed to `main` before every tick. The breaker of `coding-loop/FR-282` needs 440000 weighted tokens there and is never reached, so "C is held by its spend breaker" fails, and undoing FR-282 changes nothing the scenario can see.

## Proposed text

> - **THEN** C has at most one live loop after every tick, C is stopped by its stall or held by its spend breaker and no later tick starts another loop of it, and the coder reported at most `change_spend` × `session_tokens` plus one session's tokens

Task 3.2's fault-injection plan: turn the stall guard off (`thrice` never set); S2 fails: the run ends neither stalled nor held.

## Interim

`simulation_test.exs` holds S2 as the proposed text, committed with task 3.2 open. MEASURED: with `thrice` forced to `nil` in `runner.ex` the scenario fails on "the change is stopped".

## Decision

By: person
Date: 2026-11-25
Rationale: accept as recommended; the lane built the proposed text and its fault is caught.
