## Context

Phase 3 of three. After phase 1 a run's turns can execute on a remote host,
and after phase 2 a new run is placed by filters and one score. This phase
moves a running run, at a turn boundary only, when its host stays
overloaded, and shows the fleet's state.

## Evidence

MEASURED 2026-11-24 (readings in the phase 1 design's `## Evidence`):

- 178's lane gate refused runs at load 52.56, 73.91 and 78.92 on 32 cores,
  and read load 1.91 at 13:54. 130 read 73.43 / 67.64 / 65.67 on 16 cores at
  the same minute. A run placed on either at start does not stay on the
  better host for its life.
- RTT 130 to 178: 41.1 ms average; a new SSH connection 0.80 to 0.97 s; a
  tree bundle's transport estimated at 1 to 3 s by the route lines of 60
  gate logs.
- The warm checkout's build is 428 MB in 19,329 files and its deps 116 MB in
  10,807 files.
- Cold start of a worktree: about 8 minutes of `Worktree.prepare` per first
  run of a product (`openspec/changes/add-a-product-to-a-loop-host/proposal.md:9`).
  A warm-slot start was not measured on 2026-11-24; task 4.2 measures both.

What exists, cited:

- The keep ref and the park: `openspec/changes/free-the-slots-parked-loops-hold/design.md:49`,
  `packages/lagrange_loop/lib/lagrange/loop/gc.ex:8-9`; gc after a base
  move, `openspec/changes/keep-a-hosts-workspace-under-a-ceiling/proposal.md:34`.
- The reaper: `packages/lagrange_loop/lib/lagrange/loop/reap.ex:36`.
- Warm slots: `packages/lagrange_loop/lib/lagrange/loop/slot.ex:3`,
  `packages/lagrange_loop/lib/lagrange/loop/warm.ex:260`, the pool size per
  host, `openspec/changes/size-the-warm-slot-pool-from-the-host/proposal.md:16`;
  the readiness check, `packages/lagrange_loop/lib/lagrange/loop/ready.ex:25`.
- The disk floor on 130: `openspec/changes/reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor/proposal.md:3-5`;
  readiness before a seat, `openspec/changes/admit-only-ready-worktrees/proposal.md:17`.
- The Mac: `openspec/changes/detach-a-remote-gate-run-and-attach-by-id/proposal.md:3-14`,
  `openspec/changes/admit-coders-and-agents-by-measured-load/proposal.md:17-21`.

## Decisions

### D1. When a move may happen

Options: (a) any time, killing the turn; (b) at a turn boundary (recommended);
(c) only at a park. Recommendation: (b). A turn owns a session, child
processes and maybe a gate seat; killing it wastes the turn and risks a half
written tree. A park is too rare to balance. At a boundary the run's state is
its ref plus its record, both already on the loop host.

### D2. What moves and what is rebuilt

- **Uncommitted work** goes through the keep ref `refs/loop/<run>/<task>`,
  written as the park writes it and pushed to the canonical mirror with
  `--force-with-lease` (phase 1, `coding-loop/FR-839`). The target fetches
  it from its cache or, if the cache lags, from the canonical mirror.
- **Build caches** are taken from the target's warm slot of the run's lock
  key, else built cold. They are never copied: 544 MB in about 30,000 files
  per worktree over a link whose throughput is unmeasured, absolute paths in
  the build, and links a clone must resolve
  (`resolve-a-cloned-builds-links`, archived).
- **The agent session** is not carried. The next turn starts a new session
  with the runner's handoff prompt, the same text a resumed turn gets. Session
  files may hold tool output from the source host and stay there.
- **The source worktree** is freed only after the target's first turn has
  started; until then the source keeps it, so a failed move costs nothing
  but time.

### D3. When balancing moves a run

Options: (a) every reading; (b) thresholds with dwell and a cost gate
(recommended); (c) only on a person's command. Recommendation: (b), with all
of: the run's host over its ceiling for three readings over 10 min, another
admitted host lower by at least 0.5 per core projected, at least 30 min on
the current host, no move in the last hour, and the measured move cost of the
product (median of its last moves, else 8 min cold) under a quarter of the
run's expected remaining turn time (median turn time times remaining tasks).
`mix lagrange.loop move RUN HOST` is not added: a person changes the
placement setting instead, and the next boundary applies it.

### D4. The workstation (the Mac)

The Mac is local to the person, not to the loop. It counts as a placement
target only for a run a person started attended from a session on it, while
that session is open. Its limits: it sleeps, its network changes (a Wi-Fi
handover killed every remote prepush on 2026-11-20), its sign-in is the
person's own and short-lived, and its load is often over its ceiling. A sleep
or a lost link is the phase 1 link fault: the run waits and its next turn
goes to a server host. The Mac never holds a canonical mirror.

### D5. Failure during a move

- **The target dies before its first turn starts**: the source worktree is
  still there; the run continues on the source at the next boundary.
- **The source dies after the push**: nothing is lost; the ref is on the
  canonical mirror.
- **The source dies before the push**: the move had not started; the run is
  reaped and restarts from its last pushed ref (phase 1).
- **A full disk on the target**: the readiness check refuses; no move.
- **Backups**: the canonical mirror holds every turn's end state; host
  backups do not cover worktrees, and with a turn-end push they need not.

### D6. What the console shows

Each move is a run event `run_moved` with source, target, reason, the
readings that decided it, and the cost split into push, fetch, ready and
first-turn start. `mix lagrange.loop status --hosts` prints per host the
projected load per core, the ceiling, running turns, free gate seats and
free disk, from the same readings placement used. The run row's
`executor_host` (phase 1) and the move events give each run's history.

## Risks / Trade-offs

- [Moves thrash] → dwell 30 min, one move per hour, 0.5 per core margin.
- [A move's new session costs tokens] → the cost gate counts time only;
  open question 1 asks the person for a token bound.
- [Two worktrees of one run during a move] → the source is idle; only the
  lease holder may push.

## Migration Plan

`loop: [moves:]` defaults to `false` for one week after the change lands, so
phase 3's events and status come first; a person turns moves on.
