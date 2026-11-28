## Why

A lane that sends a gate to the loop host can wait for hours, see nothing
while it waits, and learn nothing afterwards about why a step was red. The
gate-limits audit of 2026-11-20 (design.md, Evidence) found:

- **No client deadline.** `Gatehouse.HeavyRun.Remote` reads the host in
  `listen/5` (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:253-282`)
  and the precommit offload in `listen/4`
  (`packages/gatehouse/priv/mix/gate_slot.exs:1188-1214`) until the ssh
  exits. `ServerAliveInterval=15` with `ServerAliveCountMax=4`
  (`testing/FR-1405`) keeps a live host's session open, so nothing ends the
  wait. The host unit `lagrange-lane-gate-lagrange-1` queued at 10:08:50 MSK
  and printed nothing until it was cancelled at 11:32 (5250 s), for `step
  package_surface`, which runs in 19-55 s. Hangs of 78 and 48 min were seen
  behind two prepushes that held both host seats for 108 and 122 min.
- **One host wall time for a step and a prepush.** The lane-gate entry reads
  `LANE_GATE_MAX_S_HEAVY` for both `prepush` and `step:NAME`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:110-111`),
  14400 s by default
  (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:143-145`).
  Steps run 19-474 s; green prepush walls run 2-83 min, median 39 (MEASURED
  2026-11-20).
- **A silent overload rerun.** The remote rerun of an overload red prints
  into a `StringIO` (`packages/gatehouse/lib/gatehouse/gates/overload.ex:246-265`),
  so the lane's log stops at "queued" until the rerun ends.
- **Reds without a reason.** `Gatehouse.Catches.step_red/4`
  (`packages/gatehouse/lib/gatehouse/catches.ex:104-117`) stores the gate,
  step, tree, line count and seconds, not the message. The Mac's
  `.git/gatehouse/events.jsonl` holds 599 `step_red` events, none with a
  reason; the 166 `source_rules` reds among them cannot be explained.

## What Changes

- **A remote or offloaded run's client stops waiting at a deadline**
  (`testing/FR-1430`). The deadline is the host wall time of the run's kind
  plus the host's grace and a transport margin. At the deadline the client
  closes its ssh, which the host already treats as a hang-up
  (`deployment/FR-446`), prints one line naming the host, the kind, the
  seconds waited and the host's last line, exits 124 and records no pass.
- **A step has its own host wall time** (`deployment/FR-513`). The role
  writes `LANE_GATE_MAX_S_STEP` (1800 s by default) beside the precommit and
  heavy wall times of `deployment/FR-448`; the entry reads it for
  `step:NAME`, and `LANE_GATE_MAX_S_HEAVY` stays the prepush's.
- **An overload rerun's output reaches the lane as it arrives**
  (`testing/FR-1431`). Each line of the remote rerun is printed with the
  seat's name before it, and is still kept for the step's result.
- **Every `step_red` event says why** (`testing/FR-1432`). Events hold no
  text (`verification/FR-1128`), so the event gains a `signature` of the
  message's normalised first line, as that requirement keeps a finding, and
  a `class` key (`finding`, `test`, `timeout`, `deadline`, `overload`,
  `environment` or `other`). The first line itself, at most 300 bytes,
  goes once per signature into a reasons file beside the events, and `mix
  gatehouse.events reds` lists each red with its class and reason.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the client deadline of a remote or offloaded run, the streamed
  overload rerun and the reason of a `step_red` event (`testing/FR-1430` to
  `testing/FR-1432`).
- `deployment`: the lane-gate entry's step wall time (`deployment/FR-513`).

## Non-Goals

- A bound on the host's heavy-queue wait and the starvation admission:
  `admit-a-starved-heavy-run-within-a-bound` (`testing/FR-1408`, 9 of 10
  tasks; its dev1 converge is left) and `admit-every-gate-run-through-one-seat`
  (`gates/FR-057`, the starvation age of the one queue, 0 of 8 tasks) own
  them. This change bounds the client, which those leave open.
- A short-run lane that does not wait behind prepushes: the seat shape of
  `admit-every-gate-run-through-one-seat` (`gates/FR-056`). Not duplicated
  here.
- The precommit wall time, the orphan time and the keep-alive:
  `end-a-lane-gate-run-when-its-client-hangs-up` (`deployment/FR-446`,
  `deployment/FR-448`, `testing/FR-1405`) owns them. It left steps on the
  prepush's wall time, which `deployment/FR-513` splits.
- Which steps an overload reruns and how long they wait for a seat:
  `rerun-only-load-sensitive-steps-on-overload` (`testing/FR-1378`,
  `testing/FR-1379`). This change only streams the rerun's output.
- The incident record of `end-every-gate-warning` (`gate_incident:`), which
  names a server incident in a change; this change stores a reason per red
  event and touches neither.
- Raising or lowering any load ceiling, seat count, hold bound or
  quarantine row.

## Impact

- App gatehouse: `Gatehouse.HeavyRun.Remote` (`listen/5`, the deadline),
  `Gatehouse.GateSlot.Offload` in `packages/gatehouse/priv/mix/gate_slot.exs`
  (`listen/4`), `Gatehouse.Gates.Overload` (`run/3`),
  `Gatehouse.Catches` (`step_red/4`), `Mix.Tasks.Gatehouse.Events`
  (`reds`), `packages/gatehouse/CHANGELOG.md`.
- App lagrange_host: the `loop_host` role's `lagrange-lane-gate` entry,
  `lane-gate.env.j2` and `defaults/main.yml`.
- dev1 needs a converge for the step wall time (task 4.1, a person's step).
