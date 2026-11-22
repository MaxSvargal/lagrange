## Why

`lagrange-lane-gate REPO GATE --detach` refuses a run with exit 75 and
starts nothing when every lane-gate seat of the repository is held, or
when the five-minute load is at or over the ceiling (`deployment/FR-482`,
`deployment/FR-449`;
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:584`).
The refused client gets no place in any line. Each
agent that needs a gate on the check host then retries by hand, in its own
`until` or `for` loop with `sleep 30` to `sleep 60`. Each retry sends the
bundle again and leaves a run directory of its own. Whichever retry comes
first after a seat frees takes it, so a tree that has knocked for an hour
can lose the seat to a tree that knocked once.

A second gap was found in the same reading: a gate VM that runs outside
every seat. A `mix precommit` started over SSH by hand under the gate
account was still running 18.6 hours later. Its starting shell's parent
was gone. Nothing on the host names it or ends it, and it takes about half
a core all the time. The measurements are under `## Evidence`.

## Evidence

MEASURED 2026-11-22 on the check host (32 cores), read only, from the lane
gate run directories `lane-gate-REPO-runs/ID` (2026-11-21 13:34 to
2026-11-22 01:00 UTC: `gate`, `exit`, `tree`, `entry.log`, `run.log`):

| Prepush entries | Count |
|---|---|
| Entries that ended | 266 |
| Refused, every seat held (exit 75) | 166 |
| Refused, load at or over the ceiling 48 of 32 cores (exit 75) | 49 |
| Admitted, then ended by SIGTERM (exit 143) | 16 |
| Ran to a verdict (green, red or interrupted) | 35 |

The 231 entries that did not reach a verdict break down as:
- **Refusals:** 166 + 49 = 215.
- **Stopped runs:** the 16 SIGTERM runs. 5 of them ended together at
  17:27 UTC, and the other 11 one at a time.
- **Other causes:** none. No refusal named a stale base or a second copy of
  a tree.

Precommit entries in the same window had 119 refusals: 118 with every seat
held, and 1 under the idle core floor.

What the refusals cost, from the entries of each tree:

| Gate | Trees refused | Knocking time, total | Median per tree | Longest | Never admitted | Admissions that went ahead of a tree knocking since earlier |
|---|---|---|---|---|---|---|
| prepush | 14 | 11850 s (3.3 h) | 472 s | 4468 s | 2 | 5 of 51 |
| precommit | 8 | 4681 s (1.3 h) | 518 s | 1814 s | 2 | 1 of 30 |

The retries came at a fixed 23 to 35 s for each tree. One tree was refused
66 times in 36 minutes, and another 50 times in 20 minutes.

MEASURED 2026-11-22 in the orchestrator's session transcripts on the Mac:
- 16 orchestrator subagents made 109 direct
  `ssh gate@<check host> lagrange-lane-gate REPO GATE --detach` calls.
- 27 of those calls were hand retry loops on exit 75, with `sleep 30` to
  `sleep 60`.
- The client address that the seats name is the Mac's.
- None of the Mac's heavy queue tickets names the check host. No run came
  through the heavy queue's router, whose refused route backs off 60 s in
  `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1003`.

MEASURED 2026-11-22 01:20 UTC on the check host, read only (`ps`,
`/proc/PID`, `loginctl`): a `beam.smp` running `mix precommit` under the
gate account.
- It ran in `/home/gate/manual/route-loop-checks`, in SSH session 750 from
  the Mac, opened 2026-11-21 06:44 UTC.
- It had run for 18 h 37 min under a `bash -s` whose parent was PID 1.
- It was in no lane-gate, prepush or heavy unit.
- It used 36% of a core over a 10 s sample, and 64% in `top`.

MEASURED 2026-11-22 01:21 UTC on the check host, read only (`ps`,
`/proc/PID/cmdline`, CPU ticks over 10 s). The load was 45.17, with 27.6%
steal in `top`. There were 41 `beam.smp` VMs:

| VMs | Busy-wait off | CPU over 10 s, in cores | What they are |
|---|---|---|---|
| 12 | no | 0.8 in all | lane-gate seat waiters, `mix gatehouse.heavy -- ...`, in `lagrange-lane-gate-REPO-N` units |
| 12 | no | 0.9 in all | heavy run runners, `elixir -pa ...`, in `gatehouse-heavy-ID` units |
| 5 | no | 5.0 in all | gate VMs (`mix prepush`, `mix gatehouse.step ... --all`) in heavy and prepush units |
| 1 | no | 0.4 | the stray `mix precommit` above |
| 11 | yes | 7.3 in all | test and precommit child VMs (`testing/FR-1284`) |

The 24 waiting VMs without the flags took 1.7 cores. The approved
`deployment/FR-397` sets the flags in the lane-gate and prepush units, and
the heavy runner passes the enqueuer's env on to its own unit. None of its
tasks is done yet. That makes it the owner of the flags, and this change
does not specify them again.

`heavy status` at the same time listed:
- 3 holders.
- 9 queued tickets, each with a live waiter.
- The head waiting on a held seat.

A ticket with `no waiter for` keeps its place for `abandon_after_s` (300 s)
and is then cancelled and never admitted (`testing/FR-1410`). It is not
skipped inside those 300 s. Its runner, which is still alive, admits it if
it reaches the head. So it holds up the tickets behind it for at most
300 s, as any queued ticket would.

## What Changes

- **`deployment/FR-533`: a detached run that cannot start now queues.**
  - A `--detach` entry that would be refused waits for a seat instead, in
    arrival order per repository. That covers every seat being held, and
    the load being over the ceiling.
  - It prints `lane-gate: run ID of REPO queued N` and exits 0.
  - The queue head takes the first seat that frees under the ceiling, and
    the aged heavy run of `deployment/FR-449` still comes first.
  - A second detach of the same repository, gate and tree while one is
    queued gets that run's id. A running tree is already joined by
    `deployment/FR-447`.
  - Attached entries keep exit 75, since the heavy queue's router reads it.
- **`deployment/FR-534`: a queued run can be seen, cancelled and is
  bounded.**
  - `status ID` shows `queued N`.
  - `cancel ID` removes it.
  - A run queued longer than `LANE_GATE_MAX_QUEUE_S` ends with exit 75 and
    the state `expired`.
- **`deployment/FR-535`: a gate VM outside every unit is named and
  ended.**
  - A gate or test VM of the gate account that is in no lane-gate, prepush,
    heavy or loop unit, and whose starter is gone, is listed by the lane
    gate's heavy status.
  - Past the heavy wall time it is ended, with a line in the lane gate log.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| A detached run and its run directory | `deployment/FR-482` |
| `attach` and `status` by id | `deployment/FR-483` |
| A tree already running is joined | `deployment/FR-447` |
| The wall time of a run | `deployment/FR-448` |
| The aged heavy run goes first; five-minute load | `deployment/FR-449` |
| A queued heavy ticket nobody waits on leaves the queue | `testing/FR-1410` |
| Busy-wait flags for prepush and lane-gate units | `deployment/FR-397` (approved, not built) |
| Cancelling a run on a passed base | `cancel-prepush-runs-on-a-passed-base` |

## Non-Goals

- Routing between hosts. The heavy queue's router keeps doing that, and an
  attached refusal keeps the exit it reads.
- The 16 SIGTERM endings. The 5 together match a stop of the run units,
  and the others match cancels. Neither is a refusal.
- The scheduler share of a run (`bound-a-heavy-runs-schedulers-by-its-budget`).
- Writing the agent briefs. Once a detach queues, a brief needs one detach
  and one `attach`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-533, FR-534 and FR-535 are added.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  - The queue directory and queued state.
  - `cancel`.
  - The expiry.
  - The stray VM sweep and its status lines.
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates`: the
  `LANE_GATE_MAX_QUEUE_S` setting in `lane-gate-<repo>.env`.
- No resource or migration changes.

## Metric

- Refused detached entries on the check host: baseline 215 prepush and 119
  precommit in 11.5 hours, target 0.
- Knocking time of refused trees: baseline 3.3 h (prepush) and 1.3 h
  (precommit) in 11.5 hours. Target: replaced by the queued wait, with no
  admission ahead of an earlier waiter (baseline 5 of 51 and 1 of 30).
- Gate VMs of the gate account outside every unit and older than the heavy
  wall time: baseline 1 (18.6 h old), target 0.
