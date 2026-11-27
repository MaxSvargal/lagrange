## Context

`Watch.tick/2` already resolves `base^{commit}` after `Git.fetch_base`
and passes `--base NAME` to `mix lagrange.loop run`. `Loop` stores that
commit (`commit`) but nothing reads it: the runner hands `st.base`, a
name, to `st.check`, `Handoff`, `Finish`, `PlanCheck`, `Git.start_point`
and `Staging`, each of which resolves it again. `bound-every-loop-spend`
added `Git.fork_point/3` but still passes the name to the product gate,
and its rehearsal reuse `regraded/3` commits a dirty worktree as
"CHANGE: rehearsal". `unit/4` runs `systemd-run` in the root checkout
with `MIX_ENV` among the passed variables, so every unit compiles there.

## Goals / Non-Goals

**Goals:** one tree per loop for every check, moved only by a recorded
event; no unit compiles; no inherited `MIX_ENV`; no build is read while
it is written or after it is torn, the rule that ends the torn-`_build`
incident (49 false reds, D7); no compile inside the watch's tick.

**Non-Goals:** worktree builds, gate queueing, machine shares, editing the
lane tools (D7 names their owner).

## Decisions

### D1. The pin is the stored commit plus two hashes

`Loop.commit` becomes the pin. `start` also takes `lock` (sha256 of
`mix.lock` at the commit, read with `git show`) and `config` (sha256 of
`.gatehouse.exs` at the commit, or nil). The runner's state carries
`pin: %{commit, lock, config}` beside `base`, and `base` stays only for
messages and `land`'s ref writes (compare-and-swap on the name, as now).
Alternative: re-resolve and compare at each check. Rejected: it detects
the drift but still checks a tree nobody chose.

### D2. Checks take the commit, the gate takes the fork point

`Base` (runner module) gets `pinned/1` returning the commit and
`fork/2` returning `Git.fork_point(wt, pin.commit)`. Every caller listed
in the proposal takes one of those two instead of the name:
`st.check.(wt, gate, Base.fork(st, wt), ...)`; `PlanCheck` diffs from
the fork point; `Handoff` and `Finish` name the commit;
`Git.start_point` uses the pinned commit for a new worktree; `Staging`
grades the pinned commit; the landing's grade after its rebase reads the
pin D3 moved there. This closes leftover (a) of
`bound-every-loop-spend`.

### D3. The pin moves only on a recorded event

Main brings a newer base into the branch at four places (SCR-002): the
runner's `bring_base/4`, the same merge left to an answer's turn on a
conflict (`in_turn/5`), `Finish.conflict/2`'s merge left to a repair
turn, and the landing's rebase onto the base head before its grade
(`Land`'s `attempt/7`). After each of them, before the next check, the
runner reads the newest base commit the branch holds (`git merge-base
HEAD <base>`), and when the pin is a proper ancestor of it, calls
`Loop.rebase` with it and the hash of `.gatehouse.exs` at it (SCR-003),
and records `base_merged` with both. The pin never
moves back: `bring_base/4` may merge `origin/green`, which can be older
than the pin, and that merge leaves the pin alone. Before each check, `Turn` compares the worktree's `mix.lock`
hash with `pin.lock`; on a difference it runs the worktree's deps fetch
(the prepare step of `Worktree`), records `lock_moved` and calls
`Loop.relock`. Alternative: refuse the check. Rejected by the user rule:
a moved lock is the change's own work, and fetching repairs it.

### D4. Settings from the pinned tree

Answer and resume read `.gatehouse.exs` at `pin.commit` with `git show`
into a temp file and load it through the existing `Config` loader; the
hash is checked against `pin.config`. A forward move pins the hash at
its new commit (D3), so the two differ only when the commit's file is not
the one pinned; then the answer or resume loads nothing, leaves the run
waiting and names both hashes (SCR-003). A run started before this change
(no `config`) reads the worktree's file as now.

### D5. The rehearsal commits only its own files

`regraded/3` stops committing the whole tree. The rehearsal records the
paths it writes; the grader commits those, and any other dirty path is
saved by the runner's existing keep to the run's ref and named in
`rehearsed`. This closes leftover (d).

### D6. One built checkout per content key, published whole

The key is the sha256 of: `git rev-parse <commit>:packages/lagrange_loop`
and the same tree hash for each path dependency in its `mix.exs`, the
sha256 of `mix.lock` at the commit, `System.otp_release/0`,
`System.version/0` and the `MIX_ENV`. Git already holds the tree
hashes, so the key costs a few `rev-parse` calls. Keyed by commit, every
landed commit (dozens a day) would compile again on a host already
short of CPU; keyed by content, a commit that leaves the loop's code
alone reuses the build. This is Bazel's action key, applied with git's
own hashes.

A product holds no `packages/lagrange_loop` at its commit: it takes the
loop from the `lagrange` git dependency (RESHER's `mix.exs`), so the
tree hashes cannot be read there (SCR-001). In a product the key takes,
in place of the tree hashes, the commit the product's `mix.lock` at the
pinned commit pins for that dependency; the lock hash, the toolchain and
`MIX_ENV` stay in the key. The build unit then makes a detached checkout
of the product's pinned commit, fetches its dependencies and compiles
them only: `mix lagrange.loop` compiles nothing of the product
(`configure/0` runs `app.config --no-compile`).

The watch's tick computes the key. When `$state/code/<key>` exists it
starts the unit; otherwise it starts one build unit for the key, named
after it, so a second tick finds the unit active and starts no second
build, records `waiting_for_build` on the loop's start and goes on. The
build unit makes a detached checkout of the commit at
`$state/code/.tmp-<random>`, compiles it with `MIX_BUILD_PATH` inside
it, runs `chmod -R a-w`, and renames the directory to `code/<key>`. The
rename is atomic on one file system, so a reader sees either no
directory or a whole one; nothing reads a `.tmp-` directory. A failed or
killed build leaves only its `.tmp-` directory, which `gc` removes after
an hour. This is the Nix store's publish: build aside, rename into
place, never write again.

`unit/4` passes `--working-directory $state/code/<key>`,
`MIX_BUILD_PATH` and `--no-compile` on the `mix lagrange.loop run`
call, and drops `MIX_ENV` from `@passed`. `Gate` and `Worktree` already
set `MIX_ENV=test` for their own commands, and the coder's shell gets
none. `Loop.code` records the key. `gc` removes a built checkout with no
running loop on it and older than one day; it restores write permission
first.
Alternatives:
- A `_build` per run. Rejected: one compile per key is enough, and runs
  of one key share it read-only.
- Build in the watch's process with a marker file. Rejected: a
  minutes-long compile stalls the tick, so the lapse sweep and answer
  delivery wait on it, and a marker exposes a partial directory to a
  second builder.

### D7. The torn-build incident

A torn `_build` copy, reused by every later gate run, gave 49 false
reds. The rule this change sets for every reused build is: a content
key, an atomic publish, and a read-only result. A torn directory then
never gets a final name, and a published one cannot be torn later. The
loop's built checkouts follow it here. The gate worker's shadow `_build`
and `mix gatehouse.lane.new`'s `_build` clone (`testing/FR-1033`,
`testing/FR-1034`, in `packages/gatehouse_openspec`) are where the
incident happened; they belong to the gates stream, and
`resolve-a-cloned-builds-links` is the open change that edits them.
That change, or one after it, applies D6's rule there; this change does
not edit the lane tools.

### D8. The simulation's fault kind

`Lagrange.Loop.Test.World.schedule/2` (`coding-loop/FR-307`) gets the
`truncate_build` kind: at a scheduled tick, it kills the running build
unit and deletes half of its `.tmp-` directory's files.
`coding-loop/FR-299/S5` uses it, and the seeded runs of
`coding-loop/FR-307/S5` include it from this change on.

## Reuse record

- `Loop.commit` and `Watch.tick/2`'s `rev-parse`: adopted as the pin.
- `Git.fork_point/3` (`coding-loop/FR-290`): adopted for the gate's base.
- `Worktree`'s prepare step (deps fetch): adopted for a moved lock.
- The runner's keep to the run's ref: adopted for stray rehearsal files.
- `Gc`'s sweep: adopted for old checkouts.
- `ServiceUnit`: adopted for the build unit, as for loop units.
- `Lagrange.Loop.Test.World` and `ScriptedAgent` of
  `simulate-the-loop-with-a-fake-agent`: adopted for the scenarios.
- Git's detached checkout and tree hashes: adopted for the checkout and
  its key; no new dependency.
- `lagrange_engine`'s `reuse.ex` (a content key decides reuse) and
  `flow/settings.ex` (a run keeps the settings it started with): the
  same patterns, not shared code.

## Risks / Trade-offs

- [Disk: one compiled checkout per key] → keys change only with the
  loop's code, the lock or the toolchain; `gc` after a day with no loop
  on it.
- [A key misses an input, and two different builds share a key] → the
  inputs are every tree `mix compile` reads for the loop plus the lock
  and toolchain; a build reads nothing else from the commit.
- [The first loop of a new key waits for its build] → the tick goes on
  with other changes, and the wait is one compile.
- [A unit started before deploy runs unpinned] → its next check pins
  from the stored `commit`; a nil `commit` reads the name once and pins.
- [`regraded/3` lives in `bound-every-loop-spend`, not on main yet] →
  this change lands after it; task 3.1 names the function by behaviour.

## Migration Plan

One migration adds `lock`, `config` and `code` to `loops`, nullable.
No backfill. Rollback: drop the columns; the old release reads names.
