# SCR-001: design D2 has `ScriptedAgent` log the figures and counts `park` events

Status: accepted

Recommended: accept; the world's coder `Lagrange.Loop.Test.WorldCoder`, a new support module around `ScriptedAgent`, logs each turn's prompt size and reported tokens, and a park is a `verdict` or `harness_fault` event, as `Lagrange.Loop.StreamCost` counts them.

<!-- Written by lane simfix-1125 while building tasks 2.1 and 2.2. -->

## Trigger

Signature: contradiction
Criterion: design D2 of this change; tasks 2.1, 2.2
Iterations affected: 1 (lane/simfix-1125, task 2.1)
Cost to date on this criterion: $0.00

## Current text

> 2. the `input`, `cache_creation` and `output` the `ScriptedAgent` log holds since the scenario began sum over the scenario's `bound:`;
> 3. a change's `park` events since the scenario began outnumber its `parks:` (default 1);
> 4. a prompt `ScriptedAgent` received is larger than `input_cap:` tokens, counted as its bytes divided by 4. `ScriptedAgent` logs each prompt's byte size beside its usage.

## Why the loop cannot satisfy it

1. `packages/lagrange_loop/test/support/scripted_agent.ex` is an existing test file. A task commit that changes it while no file under `lib/` changes is refused for an agent: MEASURED 2026-11-25, `mix gatehouse.openspec.task_commit simulate-the-loop-with-a-fake-agent 2.1` printed "test_integrity: packages/lagrange_loop/test/support/scripted_agent.ex: an existing test changed while no file under lib/ or priv/ did ... have a person commit it; nothing was committed" (`~/orch/simfix-work/commit-2.1.log` on 130). This change adds no runtime code by its Non-Goals, so no task of it can change `ScriptedAgent` without a person commit.
2. The loop records no `park` event kind. A parked task ends in a `verdict` event (`waiting`, `stalled`, `refused`) or a `harness_fault` event (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `record(st, run, task.change, "verdict", ...)`), and `Lagrange.Loop.StreamCost` counts exactly those as parks (`packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex`, `kind in ["closed", "verdict", "harness_fault"]`, parks are the ones not `closed`).

## Proposed text

> 2. the `input`, `cache_creation` and `output` the world's coder log holds since the scenario began sum over the scenario's `bound:`;
> 3. a change's parks since the scenario began, its `verdict` and `harness_fault` events counted once per task run, outnumber its `parks:` (default 1);
> 4. a prompt the world's coder received is larger than `input_cap:` tokens, counted as its bytes divided by 4. The world's coder is `Lagrange.Loop.Test.WorldCoder` (`packages/lagrange_loop/test/support/world_coder.ex`): it plays `ScriptedAgent` and logs each prompt's byte size beside the tokens the turn's calls reported, each call counted once.

## Interim

Built as the proposed text: `WorldCoder` is a new file, `ScriptedAgent` is unchanged. The oracle of 2.2 holds: the size is read from the bytes of the request the coder received.

## Decision

By: person
Date: 2026-11-25
Rationale: accept as recommended; the lane built the proposed text and its fault is caught.
