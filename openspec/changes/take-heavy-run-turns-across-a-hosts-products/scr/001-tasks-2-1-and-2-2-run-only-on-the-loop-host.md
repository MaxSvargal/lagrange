# SCR-001: tasks 2.1 and 2.2 are verified only on the loop host and staging

Status: accepted

Recommended: accept; give tasks 2.1 and 2.2 to a lane that may converge staging and run on the loop host, after 1.1 lands.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: blocked write
Criterion: tasks 2.1 and 2.2 of `take-heavy-run-turns-across-a-hosts-products`
Iterations affected: 1 (lane `heavy-queue`, 2026-11-13)
Cost to date on this criterion: $0.00

## Current text

> 2.1 [...] with the role's Molecule scenario asserting the variable in the
> unit. Verify the scenario and `mix host.converge --check` on staging.

> 2.2 Start the RESHER and Lagrange `prepush` together on the loop host
> twice and record the wall-clock and the timeout count [...]

## Why the loop cannot satisfy it

The lane that implemented 1.1 runs on a developer machine with no server
access: it may not ssh, it has no `ansible-playbook` or `molecule`, and
staging is converged only from a host that holds its keys. Task 2.1's
verify step is a Molecule run and a staging `--check`; task 2.2 is a
measurement on the loop host. Neither can be run, so neither can be ticked,
and role wiring committed without its scenario run would be ungraded.

## Fault layer

Plan

The tasks are right; they belong to a lane with host access.

## Proposed replacement

No text changes. Tasks 2.1 and 2.2 move to a host lane. What that lane
needs, from the 1.1 lane's reading of the role:

- `roles/loop_host/defaults/main.yml`: `lagrange_loop_host_heavy_runs`,
  1 when `lagrange_total_mb` is below 32768, otherwise unset.
- `roles/loop_host/templates/prepush.env.j2`: `PREPUSH_HOST_HEAVY_RUNS`
  beside `PREPUSH_HEAVY_RUNS`.
- `roles/loop_host/files/lagrange-prepush`: `--setenv=GATEHOUSE_HOST_HEAVY_RUNS`
  in the `systemd-run` call, beside `GATEHOUSE_HEAVY_RUNS`.
- A product whose push gate is a script runs it as
  `mix gatehouse.heavy -- <script>` (design D3).
- The role's Molecule scenario asserts the variable in the unit.

## Behavior change?

**NO**

The bound is opt-in (design D2); until the host lane sets it, every host
behaves as before.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tasks.md (no text change; 2.1 and 2.2 stay open)
- [ ] tests

## Alternatives considered

- Commit the role edits untested and tick 2.1 on the script test alone:
  rejected, the task names the scenario and the staging check as its
  verify step.

## Decision

By: person
Date: 2026-11-14
Rationale: accepted as recommended, no text changes; the tasks go to a host lane.
The orchestrator decided for the owner under standing permission 13 (full
autonomy, granted in chat on 2026-11-14).
