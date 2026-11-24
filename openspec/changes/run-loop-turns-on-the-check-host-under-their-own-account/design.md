## Context

The owner asked on 2026-11-24 for agents to work on any host of the fleet,
placed and moved by load, transparently. This draft is phase 1 of three: one
product's runs execute on the check host 178 under an account and slice of
their own, with the loop host 130 still the only dispatcher. Phase 2
(`pool-claude-accounts-and-place-runs-across-the-fleet`) pools the Claude
accounts over the fleet and places runs by a score. Phase 3
(`move-a-run-between-hosts-at-a-turn-boundary`) moves a run between hosts
and balances.

## Evidence

MEASURED 2026-11-24, read-only, as dev2 on 130.17.17.61 (13:54 MSK, UTC+3):

- **Link 130 to 178.** `ping -c 20 -i 0.3 178.172.172.255`: 20 sent, 20
  received, rtt min/avg/max/mdev 40.628/41.132/46.770/1.357 ms. Three
  `ssh gate@178.172.172.255 cat /proc/loadavg`, each a new connection: 0.86,
  0.80 and 0.97 s wall. No other command ran on 178.
- **Throughput 130 to 178** was not measured directly (no transfer was
  allowed on 178). The route lines of the gate logs below estimate a tree
  bundle's transport at 1 s (14 lines), 2 s (32) and 3 s (14).
- **178 at 13:54:** load 1.91 / 9.65 / 15.25. The same day its lane gate
  refused runs at "0 idle cores of 32, below the floor of 10 (load 52.56)",
  load 73.91 and load 78.92 (gate logs below). 178 has 32 cores and 62 GB
  (MEASURED 2026-11-21 in `admit-check-host-runs-by-a-core-budget`, approved
  on `lane/check-host-cap-1121`, not on main).
- **130 at 13:54:** 16 cores (`nproc`), load 73.43 / 67.64 / 65.67; memory
  32,093 MB, 435 MB free, 14,654 MB available, swap 8,621 of 32,767 MB used;
  `/` 296 GB, 277 GB used, 4.0 GB free (99%).
- **Gate logs of the loop on 130** (`/home/dev1/loops/_loop/gates/*.log`,
  written from 08:42 to 13:55 MSK, 68 logs, all RESHER): 39 ran on a 178
  seat (a `lane-gate: seat N of resher` line), 16 fell back with
  `route: check-178 refused the run (exit 1); running here`, 12 were decided
  local by the route and 1 had no route line. Route lines read 178 at load
  21.35 to 47.77 against its ceiling 48, and 130 at 70.64 against 24.
- **What a network file system would carry.** The shared warm Lagrange
  checkout `~/orch/rv-check-1124` holds 19,329 files in 979 directories
  under `_build` (428 MB), 10,807 files under `deps` (116 MB) and 12,911
  tracked files. Computed, not measured: a no-op `mix compile` stats every
  one of the 43,047 files; with an uncached attribute read costing one round
  trip of 41.1 ms, that is 1,769 s (29.5 min) before any work, against
  seconds on a local disk. A full compile writes about 19,000 `.beam` and
  app files, and NFS close-to-open consistency costs at least one round trip
  per closed file: 13 min more in round trips alone.
- **The earlier 24 h.** The draft `route-every-heavy-gate-to-the-gate-host`
  (`draft/offload-1124`) counted, in the 24 h to 05:42 UTC, 217 loop gate
  runs: 99 on 130 for 327,389 s of wall time and 118 on 178 for 130,573 s.
- **RESHER's off-limits directories.** RESHER's `CLAUDE.md` (line 11 at
  `resher@0586cedac9bc`) forbids reading `*/UNF_3.0.14.159/**` and
  `*/cleanroom/**`. `git ls-tree -r --name-only main` of
  `/srv/git/resher.git` lists no path under either name (0 matches), so a
  clone of the mirror on another host carries none of them.

What exists, cited:

- Fleet rows and roles: `packages/lagrange_host/lib/lagrange_host/fleet.ex:11`,
  `packages/lagrange_host/lib/lagrange_host/fleet.ex:106-107`;
  `openspec/changes/describe-the-host-fleet-in-one-file/proposal.md:3-4`
  names the three host repositories (`dev-server-host`, `check-host-178`,
  `loop-host-217`); its person step `mix host.fleet add` for 130, 178 and 217
  is unticked (`openspec/changes/describe-the-host-fleet-in-one-file/tasks.md:27`).
- One loop mirror per product: `deployment/FR-557` and `coding-loop/FR-781`
  (`openspec/changes/name-each-repositorys-mirror-once-and-end-empty-turns/proposal.md:32-40`),
  approved for the 13 commits pushed to 217 that the loop on 130 never saw
  (`openspec/changes/name-each-repositorys-mirror-once-and-end-empty-turns/proposal.md:14-16`).
- Gate routing: `GATEHOUSE_LOAD_PER_CPU`, default 1.5
  (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:128-132`); the route
  that sends a gate past the over-loaded local host to the remote seat with
  the most free cores (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:59-69`);
  on 11-22, 72 of 115 runs routed to `check-178` ran there and 43 fell back
  (`openspec/changes/automate-the-orchestrators-routine-found-on-1123/design.md:28`).
- The run slice and its CPU weights: `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml:3`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-runs.slice.j2:7`,
  `packages/lagrange_loop/lib/lagrange/loop/limits.ex:16`; the role already
  gives `prepush.slice` ten times `app.slice`'s CPU weight
  (`openspec/changes/admit-proof-lanes-by-their-weighted-share/design.md:8-9`).
- A remote run that outlives its client: `detach-a-remote-gate-run-and-attach-by-id`
  (`openspec/changes/detach-a-remote-gate-run-and-attach-by-id/proposal.md:3-14`).
- Warm slots and seeds: `packages/lagrange_loop/lib/lagrange/loop/slot.ex:3`
  (`coding-loop/FR-447`), `packages/lagrange_loop/lib/lagrange/loop/warm.ex:3`,
  `packages/lagrange_loop/lib/lagrange/loop/warm.ex:260`; the readiness check
  with its disk floor, `packages/lagrange_loop/lib/lagrange/loop/ready.ex:4`.
- Park, keep and reap: `packages/lagrange_loop/lib/lagrange/loop/gc.ex:8-9`,
  `packages/lagrange_loop/lib/lagrange/loop/reap.ex:36`,
  `openspec/changes/end-and-repair-parked-runs/proposal.md:29`.
- A product-side precedent of remote placement over NFS: tenant sandboxes,
  `openspec/changes/place-sandboxes-on-a-remote-gateway-first/design.md:109-121`
  and its hung-mount risk at `:225-227`. Those workspaces are a tenant's
  data, not a build tree of 43,000 files.

## Goals / Non-Goals

Goals: a run's turns, worktree and gates execute on 178 under their own
account, with gate verdicts on 178 unchanged by them; the run row says where
it ran; a dead link costs one turn. Non-Goals: in the proposal.

## Decisions

### D1. The unit that moves: harness, workspace and executor together

Options:

- **A. Harness, workspace and executor on one host (recommended).** The
  agent CLI, its worktree, its Bash tools, its hooks and its gates run on
  the executor host. The runner on the loop host keeps the run's record,
  reads the turn's stream over SSH and drives git in the remote worktree
  over the same connection. Each file read, edit and compile is local to
  the files; only the stream, a few git calls per turn and pushes cross the
  link. The turn command is today's `Agent.Cli` command with an
  `ssh -o ControlPath=... agent@host` prefix instead of `sudo -n lagrange-as`
  (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:22`,
  `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:190`).
- **B. Harness here, files over a network file system (sshfs, NFS).**
  Rejected: the Evidence's computed 29.5 min for one cold stat pass and 13 min
  of round trips for a compile's writes, at 41 ms per round trip. Attribute
  caching hides part of the stat cost but `mix` checks mtimes on every
  compile, and the gatehouse plugin hooks run `mix` on every commit. A hard
  mount also turns a link loss into a hung turn, the risk the sandbox design
  accepted for its tenant data.
- **C. Harness here, tools run remotely over SSH or an MCP executor.** Each
  tool call becomes a round trip (41 ms, or 0.8 to 0.97 s for a new SSH
  connection), the agent CLI's built-in Read, Edit, Grep and Glob work on
  the local disk only and would have to be replaced by MCP tools, and the
  plugin's commit hooks would run where the files are not. Kept as the
  future shape of a thin client (a Mac session that edits a remote tree),
  not for loop runs.

Recommendation: A. The runner stays on the loop host in phase 1 because the
loop store, its Postgres and the one dispatcher per product
(`deployment/FR-557`) stay there; moving the runner too would put the
loop's database connections on the link.

### D2. Which runs go to 178 in phase 1

Options: (a) every run of a product while `loop: [executor: "check-178"]` is
set and the host's agent admission (D4) admits; (b) the route's existing
score; (c) a person per run. Recommendation: (a). It is one setting a person
turns on and off, the agent admission is the only gate, and a refused
admission runs the turn on the loop host as today. Scoring is phase 2.

### D3. The remote worktree and pushes

The worktree on 178 is created by the agent account from 178's fetch cache
of the product's loop mirror (178 already receives the forward of `lagrange`,
`resher` and `ash_sdui` from 130,
`openspec/changes/describe-the-host-fleet-in-one-file/proposal.md:9-14`),
with `pushurl` set to the loop mirror on 130. Its build comes from 178's warm
slot of the same lock key (`coding-loop/FR-446`, `FR-447`), else a cold
build; `_build` and `deps` are never copied between hosts (D5 of phase 3).
Task commits and the turn-end keep ref `refs/loop/<run>/<task>` are pushed
to the loop mirror after every turn, so a turn is the most work a host loss
can take.

### D4. Isolation of the CI host

Options:

- **A. Separate Unix account and slice (recommended for phase 1).** The
  agent account is not in the gate account's groups; gate clones, pass
  stores, `/etc/lagrange/fleet.key` and the forward keys are mode 0700 or
  0750 to the gate account. A gate verdict reads only the bundle a client
  sends into a gate-owned clone, so an agent cannot change what a verdict
  sees through files. `lagrange-agents.slice` has `CPUWeight=20` against the
  default 100 of the gate account's user slice, a `CPUQuota` (proposed 8
  cores) and a `MemoryMax` (proposed 16 GB), and the turn unit sets
  `PrivateTmp=yes` so `/tmp/gl-*` and gate scratch stay apart.
- **B. Gates measure only their own cgroups.** Read the gate slice's CPU
  pressure instead of `/proc/loadavg`. Deferred: the gate admission and the
  load-sensitive tests feel the whole machine, so hiding agent load from the
  admission would admit gates into a loaded machine.
- **C. A container or VM per agent turn.** The strongest boundary, at the
  cost of a second toolchain image and a Postgres reachable from it. Left
  to the person (open question 1).

Yield (`deployment/FR-586`): the agent account admits a new turn only while
at least the row's `seat_reserve` (proposed 2) gate seats are free, no gate
waits in the host's heavy queue and the five-minute load is under 1.0 per
core. `lagrange-lane-gate` writes `/run/lagrange/agents-yield` with the
reason when it refuses a run as busy, and the agent admission reads it, so a
refused gate stops new turns until the next free seat. A running turn is not
stopped; its quota bounds it.

### D5. Failure in phase 1

- **The link or 178 dies mid turn.** The runner's SSH stream ends; it
  records the turn `harness_fault` with cause `link`. The remote turn unit
  checks its controller every 30 s and stops itself after 300 s alone, as
  the lane gate's `client_here` watchdog does
  (`openspec/changes/detach-a-remote-gate-run-and-attach-by-id/proposal.md:11-14`).
  The run returns to `waiting` (`coding-loop/FR-381`) and its next turn
  starts on the loop host from the last pushed ref.
- **A partition.** If the remote unit is still alive and later pushes, its
  push uses `--force-with-lease=<ref>:<sha the runner last saw>`; the
  restarted run has moved the ref, so the stale push is refused.
- **A full disk on 178.** The readiness check's disk floor refuses the run
  before its first turn (`packages/lagrange_loop/lib/lagrange/loop/ready.ex:4`),
  and the turn runs locally.
- **Unpushed work.** At most one turn's edits live only on 178; nothing else
  backs them up.

### D6. What the person sees

The run row, every turn event and every `gate_run` event carry
`executor_host`. `mix lagrange.loop status` prints it per running run. The
console reads the same rows; per-host load and move history are phase 3.

## Risks / Trade-offs

- [Agent load closes 178's seats] → quota, weight, yield file and seat
  reserve; task 4.2 measures refusals before and after.
- [A turn's tools reach the gate account's files] → modes checked by a probe
  row; open question 1 for a stronger boundary.
- [Two warm slots per product, one per host] → disk on 178 is the open
  question 7; the slot pool size is per host
  (`openspec/changes/size-the-warm-slot-pool-from-the-host/proposal.md:16`).
- [RESHER runs the Lagrange it pins] → RESHER gets this after a pin bump.

## Migration Plan

Nothing changes until a person adds `agents:` to 178's fleet row, converges,
signs the account in and sets `loop: [executor:]`. Removing the setting
returns every new run to the loop host.
