## Why

The owner, 2026-11-24 (translated): "It must balance: if servers are
overloaded and answer slowly, the development workspace can move to local."
Phase 1 (`run-loop-turns-on-the-check-host-under-their-own-account`) runs
turns on a remote host; phase 2
(`pool-claude-accounts-and-place-runs-across-the-fleet`) places a new run.
A run, once placed, still stays where it started until it ends, and the hosts
swing: MEASURED 2026-11-24, 178 refused gates at load 78.92 on 32 cores and
read 1.91 at 13:54, while 130 stayed at 65 to 73 on 16 cores (phase 1
design, `## Evidence`).

What exists to build a move from:

- **A run's work already leaves its worktree at a park.** A park writes the
  run's kept ref `refs/loop/<run>/<task>`
  (`openspec/changes/free-the-slots-parked-loops-hold/design.md:49`), gc keeps
  a parked run's changes under its ref first
  (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:8-9`), and the reaper
  returns an orphaned run to `waiting`
  (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:36`,
  `openspec/changes/end-and-repair-parked-runs/proposal.md:29`).
- **A new worktree starts warm when a slot of its lock key exists**
  (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:3`,
  `packages/lagrange_loop/lib/lagrange/loop/warm.ex:260`); cold, the first
  run of a product spent about 8 minutes preparing its worktree
  (`openspec/changes/add-a-product-to-a-loop-host/proposal.md:9`).
- **A Mac session dies with its network.** Every prepush started from the
  Mac against 178 on 2026-11-20 died with a Wi-Fi handover
  (`openspec/changes/detach-a-remote-gate-run-and-attach-by-id/proposal.md:3-14`),
  and the Mac runs at load 28 to 52 on 14 cores
  (`openspec/changes/admit-coders-and-agents-by-measured-load/proposal.md:17-21`).
- **Nothing records where a run ran or why it moved**: the status figures
  are per loop host (`packages/lagrange_loop/lib/lagrange/loop/limits.ex:21-23`).

## What Changes

- **`coding-loop/FR-844`: a run moves only at a turn boundary.** After a turn
  ends and before the next starts, a move writes the worktree's uncommitted
  changes to `refs/loop/<run>/<task>` as the park does, pushes it to the
  canonical mirror with a lease, creates the run's worktree on the target
  from the target's fetch cache and warm slot (or a cold build), checks the
  target's readiness, starts the next turn there with the run's handoff
  prompt as a new session, and only then frees the source worktree. Build
  caches and agent session files are never copied between hosts.
- **`coding-loop/FR-845`: balancing moves a run when the gain is clear and
  lasting.** A run moves when its host's projected load per core has been
  over the host's ceiling for three readings over 10 min, another admitted
  host is lower by at least 0.5 per core, the run has stayed 30 min on its
  host, it has not moved in the last hour, and the run's measured move cost
  is under a quarter of its expected remaining turn time.
- **`coding-loop/FR-846`: the workstation is a host for attended runs.** A
  workstation row (the Mac) takes only runs a person starts attended from a
  session on it; a sleep or a lost link is a lost link (`coding-loop/FR-839`),
  and the run moves back to a server host at its next boundary.
- **`coding-loop/FR-847`: moves and host load are visible.** Each move is a
  run event with source, target, reason, the readings that decided it and
  its measured cost (push, fetch, ready, first turn start). `mix
  lagrange.loop status --hosts` prints per host its load per core, ceiling,
  running turns and free gate seats, and the console reads the same rows.

## Non-Goals

- Moving inside a turn: a turn's session, tools and children are bound to
  its host.
- Copying `_build` or `deps` between hosts (design D2).
- Making the Mac a host for unattended runs (open question 2).

## Open questions for the person

1. **The cost of a move.** A move ends the agent session, so the next turn
   rebuilds its context from the handoff prompt and pays its tokens again.
   How many moves a day per run are acceptable?
2. **The Mac.** Should unattended runs ever go to the owner's Mac? Its
   sign-in is the person's own, it sleeps, and its network changes.
3. **"Move to local".** Does the owner mean the Mac when servers are slow,
   or the loop host when the check host is busy? This draft does both but
   takes the Mac only for attended runs.
4. **Backups.** Unpushed work is bounded to one turn by the turn-end push. Is
   that enough, or should a host loss also keep the agent's transcript?

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-844` to `coding-loop/FR-847`.

## Impact

- `packages/lagrange_loop`: the runner's turn boundary (move), the placement
  module of phase 2 (balance), the run events, `mix lagrange.loop status`.
- `packages/lagrange_host`: a fleet row role for a workstation, read by
  placement only.

## Consumers

- Lagrange's and RESHER's loops, whose turn boundary is `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: their runs leave a host that stays overloaded.
  - Cost: a new agent session per move.
  - Escape hatch: `loop: [moves: false]`, the default, keeps every run where it was placed.
- The operator on the Mac: attended runs can come to the Mac and go back.
  - Cost: a session open on the Mac.
  - Escape hatch: a fleet with no workstation row.
