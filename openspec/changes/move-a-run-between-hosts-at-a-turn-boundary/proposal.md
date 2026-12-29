## Why

The owner, 2026-11-24 (translated): "It must balance: if servers are
overloaded and answer slowly, the development workspace can move to local."
Asked what "local" means, the owner answered the same day (see
`## Decisions`): "'Locally' means a lane on the local harness; I will say
myself when to start the remote loop." So the fallback for a slow server is
not a move to another server or to the loop host: it is a hand-off of the
run's work, at a turn boundary, to a lane on the local harness, on that
harness's own host with its own workspace. Nothing starts a loop on a
remote host but the person.

This is phase 2 of two. Phase 1
(`pool-claude-accounts-and-place-runs-across-the-fleet`, `coding-loop/FR-841`
to `coding-loop/FR-843`) makes harnesses possible on any host, each running
its workspaces locally, with one account pool. This draft adds the one
movement the owner wants: from a slow server to a local lane.

Servers are slow, measured: in the 24 h to 05:42 UTC on 2026-11-24, 99 loop
gates on 130 took 327,389 s of wall time, a mean of 3,307 s, against 1,107 s
for the 118 on 178
(`openspec/changes/route-every-heavy-gate-to-the-gate-host/proposal.md:6`).
130 read load 73.43 on 16 cores at 13:54 MSK and 178 refused gates at load
52.56 to 78.92 the same day, then read 1.91 (design.md, `## Evidence`).
Tests pass at load 20 and fail at 40 to 60 on 16 cores
(`openspec/changes/admit-coders-and-agents-by-measured-load/proposal.md:23-24`).

What exists to build the hand-off from:

- **A run's work already leaves its worktree at a park.** The reaper keeps a
  run's changes under `refs/loop/<run8>/<task>`
  (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:12`), gc keeps a parked
  run's changes under its ref first
  (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:8-9`), and a parked run of
  a closed task is withdrawn (`coding-loop/FR-504`,
  `openspec/changes/end-and-repair-parked-runs/proposal.md:42`).
- **A lane can be started on a host by one command.**
  `mix gatehouse.lane.start NAME --host HOST --brief FILE` starts a lane
  agent with the house rules in front of the brief and records it
  (`coding-loop/FR-830`, `coding-loop/FR-831`, approved, unbuilt;
  `openspec/changes/start-a-lane-agent-on-a-host-from-a-brief/proposal.md:17`).
- **A new worktree starts warm when a slot of its lock key exists**
  (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:3`,
  `packages/lagrange_loop/lib/lagrange/loop/warm.ex:260`); cold, the first
  run of a product spent about 8 minutes preparing its worktree
  (`openspec/changes/add-a-product-to-a-loop-host/proposal.md:9`).
- **Nothing hands a run to a lane, and nothing records where a run's work
  went**: the reaper returns an orphaned run to `waiting` on its own host
  (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:36`), and no run
  event names the host a run's work went to.

## Decisions

The owner's answers, 2026-11-24 (translated):

1. "No, I will not move agents to 178, so leave it as it is: let them run
   their workspaces locally. 178 may get its own local harnesses later."
   A hand-off never sends work to 178 or to any server; the lane runs on
   the local harness's host.
2. "'Locally' means a lane on the local harness; I will say myself when to
   start the remote loop." Hence `coding-loop/FR-844` (hand to a local lane
   at a turn boundary), `coding-loop/FR-845` (only by measured thresholds)
   and `coding-loop/FR-846` (no step starts or resumes a remote loop; the
   person does).
3. "It is a temporary, forced decision; I may sometimes use dev1's tokens."
   A lane on the local harness takes accounts from the fleet pool of phase
   1, including an Axonn exception entry there; this draft adds no rule.
4. The question of isolating agents on 178 is moot after answer 1. The
   first draft's moves between servers, its balancing to the loop host and
   its workstation role (the former `coding-loop/FR-846`) are dropped; the
   Mac is a local harness only if the person names it one.

Decided by the orchestrator, 2026-11-24, under the owner's rule "settle
best-practice choices yourself, never ask", on the two questions this draft
left to the person (the other three are in
`pool-claude-accounts-and-place-runs-across-the-fleet`):

5. **The local harness.** 130 is the local harness of Lagrange and RESHER:
   the dev server where the orchestrator's account runs its lanes today.
   The Mac sleeps and changes network, and a lane there would die with a
   Wi-Fi handover, as every remote prepush did on 11-20
   (`openspec/changes/archive/2026-12-29-detach-a-remote-gate-run-and-attach-by-id/proposal.md:3-14`).
   While the loop itself runs on 130 a hand-off to 130 is a no-op; it acts
   once the person starts a remote loop elsewhere (217, or a harness on 178
   later).
6. **The cost of a hand-off.** A lane takes one run, and a product has at
   most two hand-offs in any 24 h, until task 4.2 has measured the cost of a
   hand-off (`coding-loop/FR-844`, `coding-loop/FR-845/S2`). Task 4.2 then
   proposes the cap's final value from the measurement.

## What Changes

- **`coding-loop/FR-844`: a run on a slow server is handed to a lane on the
  local harness at a turn boundary.** After a turn ends and before the next
  starts, the hand-off writes the worktree's uncommitted changes to the
  run's keep ref as the reaper does, pushes it to the canonical mirror
  (`deployment/FR-588`) with a lease, starts a lane on the product's local
  harness host with `mix gatehouse.lane.start` (`coding-loop/FR-830`), whose
  worktree comes from that host's fetch cache and warm slot (else cold) on
  a branch at the keep ref, and whose brief is the run's handoff prompt and
  its remaining tasks. A lane takes one run. The server run is then parked as `handed_to_lane`
  with the lane's name, and only after the lane's agent has started is the
  server worktree freed. Build caches and agent session files are never
  copied between hosts. If any step fails, the run continues on its server.
- **`coding-loop/FR-845`: only measured slowness hands a run off.** With
  `loop: [hand_to_lane: HOST]` set for the product, the watch hands a run
  off only when its server's projected load per core has been over the
  server's ceiling at three readings spanning 10 min, or the run's last two
  turns each took over twice the product's median turn time; the local
  harness host is lower by at least 0.5 per core and admits a lane; the run
  has been on its server 30 min; and the measured hand-off cost is under a
  quarter of the run's expected remaining turn time. The product has had
  fewer than two hand-offs in the last 24 h. A run on the local harness's
  own host is never handed off.
- **`coding-loop/FR-846`: the remote loop starts only on the person's word.**
  No watch, reaper, hand-off or lane hand-back starts, restarts or resumes
  a loop or a run on a host other than the local harness. A run parked
  `handed_to_lane` is not returned to `waiting` by the reaper; its tasks
  close when the lane's work lands, and the run is then withdrawn
  (`coding-loop/FR-504`). When the local harness is itself slow, nothing
  moves: one notice tells the person, naming the command the person may
  run to start the remote loop.
- **`coding-loop/FR-847`: hand-offs and host load are visible.** Each
  hand-off is a run event `run_handed_to_lane` with server, local host,
  lane name, reason, the readings that decided it and its cost split into
  push, lane start and first-turn start. `mix lagrange.loop status --hosts`
  prints per harness host its load per core, ceiling, running turns, lanes
  and free disk.

## Non-Goals

- Moving a run between servers, or from a lane back to a server (answers
  1 and 2): the lane's work returns only through its hand-back and review.
- Handing off inside a turn: a turn's session, tools and children are bound
  to its host.
- Copying `_build` or `deps` between hosts (design D2).
- Choosing a product's local harness by a rule: the person sets
  `loop: [hand_to_lane: HOST]`, and the decision above names 130 for
  Lagrange and RESHER.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-844` to `coding-loop/FR-847`.

## Impact

- `packages/lagrange_loop`: the runner's turn boundary (hand-off), the
  watch (the thresholds), the reaper (`handed_to_lane` is not reaped), the
  run events, `mix lagrange.loop status --hosts`.
- `packages/gatehouse`: none beyond calling `mix gatehouse.lane.start` of
  `coding-loop/FR-830` with a brief file.

## Consumers

- Lagrange's and RESHER's loops, whose turn boundary is `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: a run on a slow server continues as a lane on the local harness.
  - Cost: a new agent session per hand-off and a lane to review.
  - Escape hatch: with no `loop: [hand_to_lane:]`, the default, every run stays where it started.
- The orchestrator on the local harness: lanes it did not start appear in `mix gatehouse.lane.start --list` with the run they came from.
  - Cost: reviewing the hand-back like any lane's.
  - Escape hatch: removing `hand_to_lane:` stops new hand-offs at the next tick.
