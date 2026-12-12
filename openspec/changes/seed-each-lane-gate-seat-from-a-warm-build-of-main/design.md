## Context

A seat run on the check host is `git fetch`, `checkout --detach` of the
run's commit, `git clean` that keeps `deps` and `_build`, `mix deps.get`,
then the gate. Mix then compiles whatever differs between the seat's last
tree and this one. Seats are picked by whichever is free, so a seat's last
tree is unrelated to the next run's base.

## Evidence

All MEASURED 2026-11-23, read only.

- 178 user journal since 2026-11-19 (`journalctl --user`, units
  `lagrange-lane-gate-lagrange-N.service`, paired `Started` and `Consumed
  ... CPU time` lines): Lagrange precommit green n 67, wall median 394 s,
  CPU median 1,473 s, CPU total 124,394 s, 3.52 cores over wall; red n 31,
  wall median 179 s, CPU median 526 s. Units started: 39 precommits and 46
  prepushes on 11-21, 59 and 42 on 11-22.
- Compile size per seat run, from the seat output in the loop host's gate
  logs (`/home/dev1/loops/_loop/gates/`, the 40 newest logs with a
  `lane-gate: seat N ... runs tree` line): most compiled 0 to 180 files;
  7 compiled 900 to 1,222 files (all repository apps); `efca5434-precommit-f0e53f2`
  compiled 3,411 files and `efca5434-precommit-4cfcf7d` 12,926 files (hex
  dependencies included).
- One profiled compile on 130.17.17.61 (nice 19, load 66 to 70), in a
  worktree of `origin/main` seeded from the loop's warm seed: the 28
  repository apps, 2,261 files, took 604 s of CPU and 226 s of wall. That is
  the cost a seat pays for a run far from its last tree, and a warm build of
  `main` that holds the apps removes most of it.
- `mix deps.get` with nothing to fetch, observed on 130.17.17.61: 7.2 s
  of CPU and 21 s of wall.
- 178 at the time of reading: load 13.2 on 32 vCPU, 24% steal over 5 s of
  `/proc/stat`. CPU taken off the seats is CPU the hypervisor does not also
  take half of.
- ESTIMATED: about 18% of about 100 seat runs a day recompile 600 to
  1,500 s of CPU. Seeding them saves 3 to 7 core-hours a day on 178, less
  the warm build itself (at most 48 incremental compiles a day).
- MEASURED 2026-12-12 on 178, now 64 vCPU at load 86 with 18% steal
  (`cut-the-loop-hosts-cpu-overhead-found-on-1212`, `## Evidence`):
  `mix compile`, `deps.get` and `deps.compile` VMs used 3.8 of about 33
  busy cores over 21 min, and one warm-run compile used 867 CPU s. 4 of 33
  non-empty seat last logs (2026-12-05 to 12-12) rebuilt 63 to 141
  dependency apps, 3,748 to 5,130 files each. A read-only
  `mix gatehouse.openspec.id_next` in a fresh lane worktree compiled 116
  dependency apps (4,155 files) in 900 s before its timeout.

## Goals / Non-Goals

**Goals:** a seat run compiles about the diff between the run's tree and
a recent `main`, not between two unrelated lane trees.

**Non-Goals:** a warm build per lane base (too many bases a day).

## Decisions

### D1. One warm build of main per repository, copied by rule (`deployment/FR-1523`)

A user timer on the check host runs `lagrange-lane-gate REPO warm` every
10 minutes. When `origin/main` moved and the last fill is 30 minutes old,
it updates a dedicated clone `~/lane-gate/REPO.warm`, runs `mix deps.get`
and `MIX_ENV=test mix compile`, and writes `COMPLETE` with the commit and
`mix.lock` hash last. Before `deps.get`, a seat run whose `_build/.warm`
names an older warm commit (or none) replaces `deps` and `_build/test` with
hard links from the warm clone, as `Lagrange.Loop.Warm.seed_slot/4` does.
A seat newer than the warm build is left alone. Rejected: a seed per lane
base (more fills than runs), and sharing one `_build` between seats (runs
write to it).

### D2. deps.get only on a moved lock (`deployment/FR-1524`)

The seat writes the `mix.lock` hash it fetched for into `deps/.lock-hash`;
the next run skips `mix deps.get` when the hash matches, and runs it when
it does not, or when Mix then reports unchecked dependencies.

## Risks / Trade-offs

- [Hard links let a run write into the warm build] → Mix replaces beam
  files by rename, which breaks the link, as the loop seeds already rely on;
  the fill checks `COMPLETE` sizes before each copy.
- [The warm build competes with seat runs] → it runs under `nice -n 19`
  and only when no more than half the seats are held.

## Forward review

### Related changes

`start-loop-worktrees-from-a-warm-build` (approved; the same idea for
loop worktrees), `admit-only-ready-worktrees` (approved on
`draft/checks-speed-1121`), `stop-the-route-fallbacks-a-ready-seat-does-not-need`
(draft; routing).

### Options

Two-way door: one script subcommand and one timer; deleting the warm
clone restores today's seats.

### Load and time budget

MEASURED baseline 1,473 s of CPU per green precommit unit. Fill: one
incremental compile of `main` per 30 minutes at most.

### Complexity

O(files of `_build`) links per seeded run, about 6,000.

### Resource bounds

One warm clone per repository, about 230 MB; one fill at a time under a
lock file.

### Recursion and re-entry

The fill does not run a gate.

### Failure and degraded mode

A failed fill leaves the previous `COMPLETE` build; with none, seats run
as today.

### Security and tenancy

n/a: the same user and repository as the seats.

### Public interface

`lagrange-lane-gate REPO warm`; the seat log says `seeded from main SHA`.

### Observability

The `Consumed ... CPU time` of seat units in the journal; the seat log line.

### Second and third step

The loop host could read the same warm build over the network instead of
filling its own seeds.
