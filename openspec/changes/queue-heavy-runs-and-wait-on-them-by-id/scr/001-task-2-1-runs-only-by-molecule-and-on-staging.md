# SCR-001: task 2.1 is verified only by Molecule and staging

Status: accepted

Recommended: accept; give task 2.1 to a lane that may run the `loop_host` Molecule scenario and converge staging, after 1.3 lands.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: blocked write
Criterion: task 2.1 of `queue-heavy-runs-and-wait-on-them-by-id`
Iterations affected: 1 (lane `heavy-queue`, 2026-11-13)
Cost to date on this criterion: $0.00

## Current text

> 2.1 After 1.3, make `lagrange-prepush` enqueue when every seat is busy
> and make `--wait` call `wait`, and install the boot unit and
> `heavy.slice` in the `loop_host` role. Verify `loop_host_prepush_test.exs`,
> the role's Molecule scenario and `mix host.converge --check` on staging.

## Why the loop cannot satisfy it

The lane that implemented 1.1 to 1.3 runs on a developer machine with no
server access: it may not ssh, it has no `molecule`, and staging is
converged only from a host that holds its keys. Two of the task's three
verify steps cannot run there, so the task cannot be ticked.

## Fault layer

Plan

The task is right; it belongs to a lane with host access.

## Proposed replacement

No text changes. Task 2.1 moves to a host lane. Notes for it from the
1.1 to 1.3 lane:

- The queue's runner is started at enqueue, as the unit
  `gatehouse-heavy-ID` in `heavy.slice` (`systemd-run --user --collect`),
  with every environment name of the enqueuing process passed by
  `--setenv=NAME`. It does not run in `prepush.slice`, so the role must
  create `heavy.slice` and size it, or a queued run escapes the
  `prepush.slice` limits.
- The boot unit runs `mix gatehouse.heavy boot` (or the same call through
  `elixir -pa`) once per account at start; it marks `running` tickets
  `lost` and gives every `queued` ticket its runner back.
- `lagrange-prepush --wait SHORTSHA` becomes `mix gatehouse.heavy wait ID`,
  which needs the id where the exit file was; the script would keep the
  id in `prepush-SHORT.heavy`.

## Behavior change?

**NO**

The host keeps today's refusal and exit-file wait until the host lane
lands; `mix gatehouse.heavy -- CMD` already queues in this change.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tasks.md (no text change; 2.1 stays open)
- [ ] tests

## Alternatives considered

- Edit `lagrange-prepush` and tick 2.1 on `loop_host_prepush_test.exs`
  alone: rejected, the task names the scenario and the staging check as
  its verify steps.

## Decision

By: person
Date: 2026-11-14
Rationale: accepted as recommended, no text changes; the tasks go to a host lane.
The orchestrator decided for the owner under standing permission 13 (full
autonomy, granted in chat on 2026-11-14).
