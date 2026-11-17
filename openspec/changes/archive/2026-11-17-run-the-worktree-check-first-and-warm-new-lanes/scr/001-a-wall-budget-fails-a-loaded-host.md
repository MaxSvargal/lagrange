# SCR-001: a wall-clock budget fails the worktree check on a loaded host that did no more work

Status: accepted

Recommended: accept; count the 1 second budget of `gates/FR-026` in the CPU time the check spends, measured in a child process that runs only the check, and report the wall time without judging it.

## Trigger

Signature: verify-exit-3
Criterion: `gates/FR-026`, scenario `gates/FR-026/S3`
Iterations affected: 2 (landing train `land/1117e`, 2026-11-17, two prepush runs)
Cost to date on this criterion: two prepush runs stopped at their first step, and five standalone step runs

## Current text

> The step SHALL fail itself when it takes longer than 1 second.

> #### Scenario: a slow check fails itself {#gates/FR-026/S3}
> - **GIVEN** a check that takes longer than 1 second
> - **WHEN** the step runs
> - **THEN** it is red naming the budget and the time taken

## Why the loop cannot satisfy it

- MEASURED 2026-11-17 on the developer Mac (14 cores, load average 70 to 96): the landing train's prepush stopped at `worktree_check` with 5389 ms and, after the check lost its full `priv/` glob, with 1709 ms; standalone step runs took 1350, 1222, 1543 and 1566 ms, and some passed. The same check takes 80 to 112 ms on a calm host (`docs/agents/measurements.md`, "From the warm worktree build").
- The check makes about 980 file calls on this tree, at least about 750 it cannot drop (one listing per build directory and one `readlink` per entry). On a host loaded six times over its cores each call waits 1 to 2 ms for a core, so the wall time crosses 1 second with no change in the work. Listing in parallel was no faster (MEASURED 2026-11-17: 694 to 1142 ms in sequence, 1017 to 1538 ms with 32 tasks).
- The CPU time of the same check is 28 to 29 ms (MEASURED 2026-11-17, `:erlang.statistics(:runtime)` around `Warm.check/1`, wall 235 to 253 ms at load 45 to 77). A wall budget judges the host; a CPU budget judges the check, which is what the requirement is for: "a slow check cannot hide in the cheap stage".

## Fault layer

Spec

The requirement states the budget in wall time. No code change can make a wall time on a host loaded many times over its cores fit 1 second; the code is already about 10 times under the budget in work.

## Proposed replacement

> The step SHALL fail itself when the check spends more than 1 second of CPU time, the user and system time of the check's own work measured in a child process that runs only the check; the step's red names the wall time too, which is not judged.

> #### Scenario: a slow check fails itself {#gates/FR-026/S3}
> - **GIVEN** a check that spends more than 1 second of CPU time
> - **WHEN** the step runs
> - **THEN** it is red naming the budget, the CPU time spent and the wall time
> - **AND** a check that waits longer than 1 second on the wall clock while spending less than 1 second of CPU time passes

## Behavior change?

**YES**

A check that takes over 1 second on the wall clock with under 1 second of CPU, a loaded host, now passes where it was red. A check that does more work than the budget stays red. The child process adds one `elixir` start to the step's wall time and starts no `mix`.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [x] specs/gates/spec.md (the sentence and scenario above, by the person commit that accepts this SCR)
- [x] contract.yaml (no change)
- [x] design.md (D2 states the CPU budget and the child)
- [x] tasks.md (task 4.1)
- [x] tests for `gates/FR-026/S3` (`ops/test/gates_worktree_check_cpu_test.exs`), and the load-independent guard on the check's listings (`packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs`, "a built dependency costs a few listings")

## Alternatives considered

- Scale the wall budget by the host's load average. Rejected: load is a sample of other sessions' work, so the same check passes or fails by when it ran, and the scale has no measured basis.
- Land only when the host is calm. Rejected: the developer Mac stayed at load 70 to 96 for hours, and a gate that passes only on an idle host blocks every landing on a busy one.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as recommended; the CPU budget judges the check's work, the listing-count test guards the regression independent of host load.
