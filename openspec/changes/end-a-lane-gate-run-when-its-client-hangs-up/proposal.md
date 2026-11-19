## Why

On 2026-11-19 both lane-gate seats of `lagrange` on the loop host dev1
(units `lagrange-lane-gate-lagrange-1` and `-2`, started 14:33 and 14:48
MSK) ran `mix deps.get && mix precommit` on the same tree `ecfe79d7` for 4
hours. Each `bash /usr/local/bin/lagrange-lane-gate lagrange` process had
parent pid 1: the SSH session from the Mac was gone and no Mac process was
attached. The holder pids were alive, so `reclaim` in the entry
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:68-80`,
`deployment/FR-370`) counted both seats as held, and every lane's remote
run was refused with exit 75 "all 2 lane-gate seats of lagrange are busy"
until the orchestrator stopped the units by hand.

Nothing in the chain notices that the client left (design.md, Context):

- `ssh HOST lagrange-lane-gate REPO < BUNDLE` opens no terminal, so no
  SIGHUP is ever sent; the entry's `trap 'exit 129' HUP` (`lagrange-lane-gate:109`)
  never fires.
- `systemd-run --pipe` (`lagrange-lane-gate:184-190`) hands the SSH session's pipe to the unit itself. A
  systemd service ignores SIGPIPE by default, so the gate's writes into the
  dead pipe fail quietly and the gate goes on.
- `systemd-run --wait` waits for the unit over the bus and reads nothing;
  the entry waits for `systemd-run`.
- A seat is held while its holder pid lives, however long it has run.

The same tree held both seats: a second claim of a tree already running
started a second, duplicate run instead of joining the first.

## What Changes

- **A run ends when its last client hangs up** (`deployment/FR-446`). The
  entry records its SSH session process and watches it every
  `LANE_GATE_POLL_S` seconds (5). The client is gone when that process has
  exited, or when a write of the run's output to the client fails. Once no
  client is attached for `LANE_GATE_ORPHAN_S` seconds (300; 0 stops at
  once), the entry stops the unit, restores the clone, frees the seat,
  writes a line naming the hangup to the seat's run log and exits 129.
  The unit's output goes to the seat's run log, which the entry copies to
  the client, so a dead or blocked client never holds the unit. A claim
  frees a seat whose live holder has lost its client past the orphan time,
  which also clears holders started before this change.
- **A second claim of a running tree joins it** (`deployment/FR-447`). A
  bundle whose tree and gate equal a running seat's attaches to that run,
  even with every seat held: it prints the seat line with `attached`,
  copies the run's output from its start and exits with the run's status.
  It takes no seat and starts no unit. The run goes on while any client is
  attached. This follows the attach of `lagrange-prepush` for a sha that is
  already running (`deployment/FR-393`).
- **A run has a wall time** (`deployment/FR-448`). The role writes
  `LANE_GATE_MAX_S_PRECOMMIT` and `LANE_GATE_MAX_S_HEAVY` (prepush and
  steps) into `lane-gate-REPO.env`. A run at its wall time is stopped and
  the entry exits 124, the exit `testing/FR-1356` gives a hung heavy run.
  The unit carries `RuntimeMaxSec` of the wall time plus a grace, so
  systemd stops it even if the entry is gone, and a claim frees a seat
  whose run started longer ago than that.
- **The client gives up a silent host** (`testing/FR-1405`). Every ssh that
  gatehouse opens to `lagrange-lane-gate` sets `ServerAliveInterval=15` and
  `ServerAliveCountMax=4`. A run that started and then lost its host ends
  non-zero with a line naming the host, and records no pass.

## Non-Goals

- Why each of the two runs took 4 hours. The units were collected and their
  output went into a closed pipe, so nothing remains to read. This change
  keeps the last run log of each seat, so a long run can be read next time,
  and bounds every run by its wall time whatever the cause.
- The agent's 10-minute timeout on a foreground `mix precommit`. When it
  kills an offloaded precommit, this change frees the seat after the orphan
  time, and a rerun of the same tree inside that time joins the run.
  Changing the timeout belongs to the lane protocol.
- Lowering the host's `ClientAliveInterval 300` / `ClientAliveCountMax 2`
  (`deployment/FR-013`, role `access`). It already ends a dead session
  within 10 minutes. See design.md, Open Questions.
- Seat counts, the idle-core floor, the load ceiling, slices, and the heavy
  queue's own hang check (`testing/FR-1356`).
- `lagrange-prepush`, which already runs detached with a log and an exit
  file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-446`, `deployment/FR-447` and
  `deployment/FR-448`. `deployment/FR-447` takes the place of the exit 75
  of `deployment/FR-370` for a claim whose tree and gate are already
  running; `deployment/FR-370` is in the approved change
  `spend-a-gates-wall-time-on-its-idle-cores` and not yet archived, so it
  is not modified in place.
- `testing`: adds `testing/FR-1405`.

## Impact

- lagrange_host: the `loop_host` role's `files/lagrange-lane-gate`,
  `templates/lane-gate.env.j2` and `defaults/main.yml`; a new test file
  `test/loop_host_lane_gate_hangup_test.exs`. The tests of
  `deployment/FR-370` and `deployment/FR-422` in
  `test/loop_host_lane_gate_test.exs` stay as they are.
- gatehouse: the ssh options of `Gatehouse.GateSlot.Offload`
  (`priv/mix/gate_slot.exs`) and `Gatehouse.HeavyRun.Remote`
  (`lib/gatehouse/heavy_run/remote.ex`); a new test file
  `test/gatehouse/lane_gate_keepalive_test.exs`.
- The seat line `lane-gate: seat N of REPO runs tree TREE ...` keeps its
  prefix, so both clients parse an attached run as a started one.
- The loop host dev1 after a converge: holders started before the converge
  are freed by the first claim after their orphan time.

## Consumers

- Lagrange itself: its lanes reach dev1's lane-gate seats through the
  `handback: [host: "dev1@130.17.17.61"]` seat of `.gatehouse.exs`, the seat
  `Gatehouse.HeavyRun.Remote.seats/1` falls back to. A lane whose session
  ended no longer holds a seat for hours, and a rerun of the same tree
  joins the running one.
  Cost: none in code; a converge of dev1.
  Escape hatch: `lagrange_loop_lane_gate_orphan_seconds` and the two wall
  times in the host's inventory; `GATEHOUSE_LOCAL_ONLY=1` keeps every run
  local.
- RESHER: its `.gatehouse.exs` names no `handback:` host today, so its
  lanes take no lane-gate seat; once it names dev1, it gets the same
  behaviour.
  Cost: none.
  Escape hatch: as for Lagrange.
