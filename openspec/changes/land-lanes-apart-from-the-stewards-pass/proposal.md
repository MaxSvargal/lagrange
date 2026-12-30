## Why

On 2026-12-31 at 00:11 MSK on host 178 the steward offered four RESHER lanes. One conflicted, three merged and compiled, then the step that writes the Ash sections found no room on the host: `lagrange-mix` ended with exit 75, "no room". The landing (`packages/gatehouse/lib/gatehouse/hotfix_land.ex:405`) read that as a red of the tree, split the batch and wrote `RED <sha>: compile: red: lagrange-lane-gate: ... under the 6172 MB of resher` for each of the three (`last-landing-resher.log`). No lane was red and none landed.

Two more faults stand behind it:

- The landing runs inside the pass of the steward (`packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:68`), with 40 minutes of the unit's 45. A RESHER batch needs 60 to 90 minutes on a loaded host (one compile took 33 minutes, one static step 35), so it can hardly end there, and every other duty of the steward waits meanwhile. The pass also forbids its children to wait for room, since a wait would hold the pass.
- A lane that conflicts, was killed or was cut is started again by the `mix` arguments in `NAME.launch`. The documents named `mix lagrange.lane launch`, a task that does not exist, so no lane was ever started again. Lanes on 178 start from a queue file.

## What Changes

- **`landing/FR-014`**: a step that ended with no verdict (no room, a deadline, a kill) is no red. The landing ends with exit 75, splits nothing and names no branch red.
- **`coding-loop/FR-12474`**: the landing runs apart from the pass, in a unit of its own per repository, with hours to end in and an hour for each step to wait for room. The pass does the rest and reads the outcome from the reports.
- **`coding-loop/FR-12475`**: a lane with no `NAME.launch` is started by the command the host profile names in `lane_launch`.
- **`coding-loop/FR-12476`**: a red the landing names for a lane counts though a step had waited for room before it.
- **`coding-loop/FR-12438`**: its first sentence speaks of a landing, no longer of a pass.

### Where the landing runs

Chosen: a template pair `lagrange-landing@REPO.service` and `.timer` in the `loop_host` role, one instance for each repository of the policy, running `mix lagrange.loop steward --land --repo REPO` as the steward's account. A oneshot unit runs one landing of a repository at a time, a slow product holds back no other, and the unit's wall is the bound.

Rejected:

- `systemctl start --no-block` from the pass: the account would need a sudoers line for the unit.
- A detached child of the pass: systemd kills it with the control group of the oneshot when the pass ends.
- `mix gatehouse.heavy enqueue` and `systemd-run --user`: both need a user session, which a system account has not.
- One unit for all repositories: a RESHER batch would hold the platform's landings for hours.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: ADDED `landing/FR-014`.
- `coding-loop`: ADDED `coding-loop/FR-12474`, `FR-12475`, `FR-12476`; MODIFIED `coding-loop/FR-12438`.

## Non-Goals

- `mix lagrange.ship`, `mix lagrange.land` and `Lagrange.Loop.Land`: a step with no verdict stays their red. The steward reads the busy host from the output of `mix lagrange.ship`, as before.
- Keeping the proofs a landing passed for the next landing of the same branches.
- The program that puts a lane in the queue of host 178: the host's side writes it.

## Metric

| Item | Baseline (MEASURED 2026-12-31) | Target |
|---|---|---|
| Lanes written `RED` for a busy host, one landing of three | 3 | 0 |
| Longest landing the steward can end | 40 min | 5.5 h |

## Impact

- `gatehouse`: `hotfix_land.ex`, `landing.ex`, `merge_drivers.ex`, `static_check.ex` of `packages/gatehouse/lib/gatehouse/`.
- `lagrange_loop`: `steward.ex`, `steward/handback_land.ex`, `host_profile.ex`, `commands.ex` and the `lagrange.loop` task.
- `lagrange_host`: the `loop_host` role (the two units, the policy's timers, `lane_launch` in the profile) and the `egress_proxy` role (the proxy of the steward reaches the landing). The units arrive with a converge of the role; until then `mix lagrange.loop steward` lands inside the pass as it does now.
