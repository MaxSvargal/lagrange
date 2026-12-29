## Context

Phase 2 of two. Phase 1 (`pool-claude-accounts-and-place-runs-across-the-fleet`)
lets a harness live on any host of the fleet, each running its workspaces
on its own host, with the Claude accounts one pool. The owner's answers of
2026-11-24 (proposal, `## Decisions`) make "move to local" a hand-off to a
lane on the local harness, never a move to a server, and keep starting a
remote loop a person's act. This draft hands a run from a slow server to
such a lane at a turn boundary, by measured thresholds, and shows it.

## Evidence

MEASURED 2026-11-24, read-only, as dev2 on 130.17.17.61:

- **Servers answer slowly for hours.** 130 read load 73.43 / 67.64 / 65.67
  on 16 cores at 13:54 MSK (4.6 per core, against the gate ceiling of 1.5
  and the loop's turn admission of 2.0); 178 refused gates at load 52.56,
  73.91 and 78.92 on 32 cores and read 1.91 at 13:54. At 18:30 MSK 130 read
  43.44 / 39.84 / 31.79.
- **Gate logs of the loop on 130** (`/home/dev1/loops/_loop/gates/*.log`,
  08:42 to 13:55 MSK, 68 logs, all RESHER): 39 ran on a 178 seat, 16 fell
  back with `route: check-178 refused the run (exit 1); running here`, 12
  were decided local by the route and 1 had no route line.
- **Wall time on a loaded server.** In the 24 h to 05:42 UTC, 99 loop gates
  on 130 took 327,389 s (mean 3,307 s) and 118 on 178 took 130,573 s (mean
  1,107 s) (`openspec/changes/route-every-heavy-gate-to-the-gate-host/proposal.md:6`).
  A turn that runs its gates on a loaded host is about three times slower.
- **What a hand-off would carry if caches were copied.** One warm Lagrange
  build is 428 MB in 19,329 files under `_build` and 116 MB in 10,807 files
  under `deps`; RTT 130 to 178 is 41.1 ms and a new `ssh` connection 0.80
  to 0.97 s. A hand-off copies neither (D2).
- **Cold start of a worktree**: about 8 minutes of `Worktree.prepare` per
  first run of a product
  (`openspec/changes/add-a-product-to-a-loop-host/proposal.md:9`). A
  warm-slot start was not measured; task 4.2 measures both.

What exists, cited:

- The keep ref and park: `packages/lagrange_loop/lib/lagrange/loop/reap.ex:12`,
  `packages/lagrange_loop/lib/lagrange/loop/gc.ex:8-9`,
  `openspec/changes/archive/2026-12-29-free-the-slots-parked-loops-hold/design.md:49`.
- The reaper's return to `waiting`: `packages/lagrange_loop/lib/lagrange/loop/reap.ex:36`;
  withdrawal of a parked run of a closed task,
  `openspec/changes/end-and-repair-parked-runs/proposal.md:42`.
- The lane start on a host and its record: `coding-loop/FR-830`,
  `coding-loop/FR-831`,
  `openspec/changes/start-a-lane-agent-on-a-host-from-a-brief/proposal.md:17`.
- Warm slots and readiness: `packages/lagrange_loop/lib/lagrange/loop/slot.ex:3`,
  `packages/lagrange_loop/lib/lagrange/loop/warm.ex:260`,
  `packages/lagrange_loop/lib/lagrange/loop/ready.ex:25`; the disk floor,
  `openspec/changes/reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor/proposal.md:3-5`.
- The load ceiling and the turn admission:
  `openspec/changes/admit-coders-and-agents-by-measured-load/proposal.md:7-16`.

## Decisions

### D1. When a hand-off may happen

Options: (a) any time, killing the turn; (b) at a turn boundary
(recommended); (c) only at a park. Recommendation: (b). A turn owns a
session, child processes and maybe a gate seat; killing it wastes the turn
and risks a half-written tree. A park is too rare to help a slow server. At
a boundary the run's state is its ref plus its record.

### D2. What is handed off and what is rebuilt

- **Uncommitted work** goes through the keep ref, written as the reaper
  writes it and pushed to the canonical mirror (`deployment/FR-588`) with
  `--force-with-lease`. The lane's branch starts at that ref, fetched from
  the local host's cache or, if the cache lags, from the canonical mirror.
- **Build caches** come from the local host's warm slot of the run's lock
  key, else a cold build. They are never copied: 544 MB in about 30,000
  files, absolute paths in the build.
- **The agent session** is not carried. The lane's brief is the run's
  handoff prompt (the text a resumed turn gets) and the run's remaining
  tasks, so the lane starts a new session.
- **The server worktree** is freed only after the lane's agent has started
  (its `lanes.tsv` row of `coding-loop/FR-831` exists and the process
  lives); until then a failed hand-off costs only time.

### D3. When a run is handed off

Options: (a) every reading over the ceiling; (b) thresholds with dwell and
a cost gate (recommended); (c) only on a person's command. Recommendation:
(b), all of:

- the server is slow: its projected load per core (five-minute load plus
  one run's measured cores, over cores) over its ceiling at three readings
  spanning at least 10 min, or the run's last two turns each over twice the
  product's median turn wall time;
- the local harness host's projected load per core is lower than the
  server's by at least 0.5, and it admits a lane (disk floor, an account of
  the pool signed in there and not held, its lane count under its limit);
- the run has been on its server at least 30 min;
- the product has had fewer than two hand-offs in the last 24 h;
- the product's measured hand-off cost (median of its last 5, else 480 s
  cold) is under a quarter of the run's expected remaining turn time
  (median turn time times remaining tasks).

A run is handed off at most once; it never comes back automatically. The
server and the local host being the same host ends the check at once.

### D4. The remote loop is the person's (answer 2)

No automatic path goes from local to remote. The reaper skips runs parked
`handed_to_lane`. A lane's hand-back goes to review and lands like any
lane's; when its tasks close, the parked run is withdrawn by
`coding-loop/FR-504`. When the local harness itself is over its ceiling,
the watch moves nothing and sends one notice per product per hour naming
the readings and the command the person may run to start the remote loop;
it never runs it.

### D5. Failure during a hand-off

- **The lane fails to start** (refused admission, no account, disk floor):
  the server worktree is still there; the next turn runs on the server and
  the run log names the refusal.
- **The server dies after the push**: nothing is lost; the ref is on the
  canonical mirror and the lane continues.
- **The server dies before the push**: the hand-off had not started; the
  reaper handles the run as today.
- **Unpushed work**: at most one turn, as today.

### D6. What the person sees

`run_handed_to_lane` with server, local host, lane name, reason, readings
and the cost split into push, lane start and first-turn start; the lane's
`lanes.tsv` row names the run it came from. `mix lagrange.loop status
--hosts` prints per harness host the projected load per core, the ceiling,
running turns, lanes and free disk, from the same readings D3 used.

## Risks / Trade-offs

- [A hand-off's new session costs tokens] → once per run, one run per lane,
  and at most two hand-offs per product per 24 h until task 4.2 has measured
  the cost (proposal, `## Decisions`, 6).
- [Lanes pile up on the local harness] → the lane admission of D3 refuses
  over its limit, and the run stays on its server.
- [Two worktrees of one run during a hand-off] → the server one is idle;
  only the lease holder may push.

## Migration Plan

`loop: [hand_to_lane:]` is unset by default, so events and `status --hosts`
come first; a person sets it per product.
