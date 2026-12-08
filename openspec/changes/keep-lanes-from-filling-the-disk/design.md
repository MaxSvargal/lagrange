## Context

Related changes, and what each leaves to this one:

- `prepare-a-worktree-once-per-lock` clones `deps/` and a build into a
  lane worktree (`Ops.Lanes.prepare/2`, `seed_builds/2`). Its clones are
  cheap until compiled; this change measures what a compile makes of
  them and guards the disk it fills.
- `hand-back-a-lane-after-a-trial-merge` writes `mix gatehouse.handback`,
  which builds a throwaway worktree and a full umbrella in it. This change
  adds that command's precondition and its environment end, so it lands
  after it.
- `run-fewer-quieter-gates-within-a-budget` owns the step budget and the
  quiet printer. The floor is a precondition of the run, not a step, and
  the `ENVIRONMENT` row goes through the same printer.
- `make-the-gates-agree` owns the pass ledger (`run_with_ledger/3`) that
  an environment step must not write to.

A search of the repository found no worktree-removing task to extend:
`ops/lib/lanes.ex` is the table of test lanes (`Gatehouse.Tests.Lanes`),
not worktrees; `Lagrange.Loop.Worktree` only adds them; the one removal is
a line in `lagrange-reviewer/references/landing.md` step 6 (`git worktree
remove LANE`), which runs for the lane just landed. `mix
gatehouse.lanes.prune` is new, in `gatehouse` beside `mix gatehouse.lanes`
(which runs test lanes, a different word for a different thing).

### Measurements

MEASURED 2026-11-06 on the owner's macOS laptop (Darwin 25.5, APFS,
a 926 GiB data volume at 96% used with 41 to 44 GiB free), at a load
average of 47 to 66 with 16 sessions open, in this lane's worktree
(6,366 tracked files). "Physical" is the `df` drop around the step, so it
carries tens of MiB of noise from other writers and is read only where it
is far above that; "logical" is `du -sk`, which counts a clone's shared
blocks again.

| What | Logical | Physical | How |
|---|---|---|---|
| A fresh lane tree | 40.9 MiB | 45.5 MiB | `git archive HEAD` into an empty directory |
| `_build` cloned into it | 470 MiB | 18.7 MiB (noise) | `cp -c -R`, as `Ops.Lanes` clones |
| `deps/` cloned into it | 111 MiB | none (noise) | the same |
| Root `_build/test` recompiled in that clone | 474 MiB | **374 MiB** | `MIX_ENV=test mix compile`, 123 s |
| One package build, `gatehouse` | 43.6 MiB | 48.9 MiB | `mix compile` in the package, 136 s |
| One package build, `lagrange_web_kit` | 163 MiB | 622 MiB (df, over-read: other sessions wrote during the 392 s) | `mix compile` in the package, 392 s; the main checkout's largest package build is 205 MiB |

The 374 MiB is the clone diverging: the same `_build` that cost nothing
to clone costs about what it weighs once compiled in the clone, which is
why a trial-merge hand-back (a fresh tree, a clone, a full umbrella
compile) is a 0.4 GiB step.

The 42 lane worktrees standing under `lagrange-wt` that day (after the
clean ones of merged lanes had been removed, about 45 GiB):

| Measure | Value |
|---|---|
| Logical size of all 42 | 52.3 GiB: mean 1.24 GiB, median 869 MiB, p90 2.2 GiB, largest 5.5 GiB |
| Root `_build` in all | 14.9 GiB |
| Package and `ops` builds, in 32 of the 42 (a lane suite ran there) | 22.1 GiB |
| `tmp/` (the canary and starter products a prepush builds), in 7 | 6.6 GiB |
| Real `deps/` copies (the rest link or have none) | 3.1 GiB |
| The largest prepush leftover (root build 0.46, package builds 2.69, `tmp/` 1.67) | **4.8 GiB** |

In the main checkout the 22 package builds sum to 1.0 GiB (largest 205
MiB) and `tmp/starter` holds 153 MiB. `docker system df` showed 16.5 GB
of images, 5.2 GB of volumes (2.1 GB reclaimable) and 4.1 GB of build
cache; Docker Desktop's VM disk lives on the same volume, which is how a
full volume turned a container read-only.

### Measurements, host 178 (aborted-fetch garbage)

MEASURED 2026-12-08 by the orchestrator on 178: the seat-1 clone
`/home/gate/lane-gate/resher` held 3650 `tmp_pack_*` files, 290 GB
(`git count-objects -v`: garbage 3650, size-garbage 270.56 GiB), written
2026-12-04 to 12-06; the disk went from 48% to 80% used. The
orchestrator removed the files older than a day by hand.

MEASURED 2026-12-08 10:45 by lane `lgtmppack-1208` on 178, read only:

| What | Value |
|---|---|
| The mirror `/srv/git/resher.git` | 91 MB (`count-objects`: 63.9 MiB packed, 22.3 MiB loose) |
| Mean size of one garbage file of the incident | 290 GB / 3650 = 79 MB, about a whole fetch of the mirror |
| Seat clones holding garbage | the first only (`resher`), none of `resher-2` to `resher-24` |
| Refs in the seat-1 clone | 2035 under `refs/heads`, 2040 under `refs/remotes` |
| `lane-gate-resher-seat-moved` last written | 2026-12-06 20:54 |
| Runs recorded under `lane-gate-resher-runs` | 393 on 12-04, 211 on 12-05, 18 on 12-06 |
| Commits on the mirror's `main` | 332 on 12-04, 352 on 12-05, 53 on 12-06 |
| `/home` at the measurement | 48% used, 446 GB free |

Cause, read from the code against those figures. Every fetch the entry
makes before a seat is taken (the seat report, the `--commit` wait, the
bundle's base and probe) goes into the first clone, which is why only
`resher` filled. Of those, one is stopped by design: the seat report's
`timeout 5 git fetch -q origin` (`b2fd13e1a`, 2026-11-28), run at most
once per five minutes. On 12-04 and 12-05 main moved several hundred
times a day on a host at its load ceiling, so a fetch could take longer
than 5 s; `timeout` killed `index-pack`, its `tmp_pack_*` stayed, and the
next report started the same fetch from nothing. `git gc --auto` keeps
such files for two weeks (`gc.pruneExpire`), so nothing removed them. Not
verified: the account's journal for 12-05 and 12-06 is not readable by
the lane's account (not in `adm` or `systemd-journal`), and the five-minute
throttle bounds the report alone to 864 fetches over three days, so other
fetches of the first clone stopped with their entry (a stale holder's
SIGTERM, an orphan stop) likely add the rest. The fix does not depend on
which killer: any fetch the helper runs cleans up after itself, and a
fetch killed with the helper is swept by the next one or the daily prune.

## Decisions

### D1. A floor per kind of run, derived from the measured footprint

The default floor of a kind is 1.5 times the largest measured footprint
of that kind, rounded up to a whole GiB:

| Kind | Footprint | Floor |
|---|---|---|
| `precommit` | 0.37 GiB, a root recompile | 1 GiB |
| `handback` | 0.42 GiB, a fresh tree and a root recompile, plus its whole-tree checks' package compiles, not measured until the command exists | 2 GiB, twice the rounded figure, until task 1.3 measures it |
| `prepush` | 4.8 GiB, the largest leftover | 8 GiB |

`GATEHOUSE_DISK_FLOOR` (MB) sets every kind's floor, `0` turning the
check off; `budget: [disk_floor_mb: N | %{kind => N}]` in `.gatehouse.exs`
sets it for a project; the environment wins. This mirrors
`GATEHOUSE_MEM_RESERVE`, which `Gatehouse.Budget.reserve/1` already reads.
Alternatives: one floor for every kind (rejected: a commit would wait on
the room a prepush needs, or a prepush on a commit's); a percentage of the
volume (rejected: 1% of 926 GiB is 9 GiB for a commit, and a small CI disk
would never pass).

### D2. `Gatehouse.Disk` reads the room and answers one question

`Gatehouse.Disk.free/1` runs `df -Pk` on each path (POSIX, so macOS and
Linux read the same columns), the checkout's `_build` and the system temp
directory, and returns the lower byte count, or `nil` when `df` is
missing or its output unreadable. `Gatehouse.Budget.inputs/1` gains a
`disk` field from it, and `Gatehouse.Disk.check(kind, opts)` returns `:ok`
or `{:environment, :disk, line}`. A seam, `:free` in `opts` (the pattern
`Gatehouse.Tests.Lanes` uses for `free:`), lets a test give a reading
without filling a disk.

A reader that returns `nil` lets the run go on with one line saying so
(`testing/FR-1057/S4`). Refusing there would stop every run on a host
without `df`, a defect the platform can tolerate.

### D3. The check runs after the heavy lock, before the first step

`Gatehouse.Gates.main/3` holds the machine's one heavy run for `prepush`
(`Gatehouse.HeavyRun.hold/2`), which can wait for hours. The check goes
inside `run_gate/3`, after the lock and before `export_child_env/0`, so it
reads the room when the work starts and not when it queued. The wait is
not refused: a holder that frees room is the usual end of one.

### D4. A disk bound in the plan

`Gatehouse.Budget.plan/2` already takes the least of a CPU, a memory, a
Docker and a lane bound. It gains `disk-bound`: `(free - floor) / lane
build`, with a lane build of 256 MiB, above the 205 MiB of the largest
package build measured, kept as the `disk:lane` row beside the other
`@fallback` costs. A run with 10 GiB free over an 8 GiB floor gets two
units (`testing/FR-1057/S5`), so the lanes of a prepush do not together
spend the room the floor kept for the run.

### D5. `environment` is a result status, confirmed by a probe

`Gatehouse.Result.status` gains `:environment`, with `kind: :disk |
:read_only | :docker` in `message`'s companion field. `Gatehouse.Environment`
holds the signatures (the strings of `testing/FR-1059`) and the probes:

- disk: `Gatehouse.Disk.free/1` below the run's floor, or a write probe
  (create and remove one small file) failing in `_build` or the temp
  directory;
- read-only: the write probe failing with `:erofs`, or `:eacces` on a
  directory the run created;
- docker: `docker info` failing within 10 s.

A failed step is `environment` only when its output holds a signature of
the kind and the kind's probe confirms the cause when the step ends. This
is the reason for both halves. A signature alone calls a test that
asserts on an `ENOSPC` message an environment failure, and a green rerun
never shows the code's own failure; a probe alone calls any failure on a
tight disk environmental. Both together name the fault the person can
fix. A signature the probe does not confirm stays `failed`
(`testing/FR-1059/S4`). Free space is read when the step ends, and a step
that fails by filling the disk usually leaves it below a floor of
gigabytes; a step whose own cleanup freed the room is rare and lands as
`failed`, which a rerun then settles.

Alternative: classify by exit code. Rejected: `mix test` and the
compiler both exit 1 for every cause.

### D6. A run with an environment step records nothing and exits 75

`Gatehouse.Gates.report/2` counts `environment` apart from `failed` and
`blocked`. Any `environment` step makes the run exit 75, with the other
failures printed above it: the code failures are real and shown, but the
run was cut short, so it writes no verdict and no ledger row for the
`environment` step (`record/4` already takes only `:ok` and `:warned`);
`Gatehouse.Catches.record/3` and `Gatehouse.Memory.record/2` skip it, so
the catch report does not credit a step for a full disk. A step blocked by
an `environment` step prints `skipped, <step> environment` and not
`failed`. `--json` prints `"status":"environment","kind":"disk"` for it.

A hand-back verdict of the same shape is not written either, which is
what `testing/FR-1058` keeps: a red record on a tree keeps the next
commit and the next landing refusing (`hand-back-a-lane-after-a-trial-merge`
D1), so one written for a full disk would be the false red of the
incident, kept. The throwaway worktree is removed on every exit,
because it is the thing that fills the disk.

Exit status 75 is `EX_TEMPFAIL` of `sysexits.h`: not 1, which a caller
reads as red, and not one of the loop's own exit codes (10, 12, 16, 20).

### D7. Consumers read the status, and the commit hook says why

- **The loop.** `Lagrange.Loop.Gate.parse/2` today turns a non-zero exit
  with no findings into one finding, "the gate failed (exit N) and named
  no finding", which reaches a coder. It gains `environment: kind | nil`,
  the check carries no findings for it, and the runner ends the task's
  run `waiting`, an existing outcome with exit code 10, with a recorded
  event naming the kind, without counting a repair or a restart.
  `waiting` is the loop's existing stop for work that is not wrong; task
  5.2 reads the runner to confirm that outcome fits and records the
  choice here if it does not. Task 3.1 confirmed it fits: `judge/8` parks
  the task through the existing `park/5` (ask, kept ref, `waiting`
  verdict), so the person's answer resumes the same session.
- **The commit hook.** `precommit.sh` blocks a commit on any non-zero
  `mix precommit`. On 75 it still blocks, but the message it prints is the
  `environment:` line, so the agent reads "free space with `mix
  gatehouse.lanes.prune`" and not a false failure; the commit is made
  again once there is room. Letting a commit through unchecked was
  rejected: a gate that passes whenever the disk is full is a gate an
  environment can switch off, and the commit costs one command to retry.
  Under the background gate of `hand-back-a-lane-after-a-trial-merge` the
  commit is already made, and a 75 simply records no verdict.

### D8. `mix gatehouse.lanes.prune` removes only what is finished and clean

It reads `git worktree list --porcelain` and judges each linked worktree:

1. **Skipped, with a reason:** the main checkout (the first entry), the
   worktree that is the current directory, a locked one (`locked` in the
   porcelain), a prunable one whose directory is gone (`git worktree
   prune` is the right tool for those and is not run here).
2. **Held by the base.** The base ref is `Gatehouse.Base.ref/1`. A
   worktree's work is held when its head is an ancestor of the base
   (`git merge-base --is-ancestor`) **and** is not a commit of the base's
   own first-parent line (`git rev-list --first-parent BASE`), or when
   `git cherry BASE HEAD` shows no `+` line and at least one `-` line (a
   rebased or cherry-picked landing). The first-parent test matters: a
   lane just cut from the base has a head that is an ancestor of the
   base, so a bare ancestor test would remove a lane before its agent
   made a commit. A landing by `--no-ff` merge
   (`landing.md` step 4) puts the lane's head on a side line, so it
   passes; a fast-forward landing puts it on the first-parent line and is
   kept, the cost of never removing a live lane being a few kept worktrees
   a person can remove by hand.
   A worktree whose head is not held by the base is also finished when its head is on a remote branch (the base's or another: `git branch -r --contains HEAD` is not empty), no process has it as its working directory and no `claude -p` process names its lane (`scr/001`). The process table is read, never a report line. The reasons printed for the kept ones are `dirty`, `unpushed`, `in use` and `lane live`; the only copy of a removed lane's commits is then the remote branch, which the owner accepted on 2026-11-25.
3. **Clean.** `git -C W status --porcelain` is empty. Ignored files do not
   appear in it, so `_build/` and `deps/`, the bytes that matter, do not
   make a worktree unclean; this was checked with git 2.50.1: `git
   worktree remove` without `--force` removes a worktree holding an ignored
   `_build` and refuses one holding an untracked file.
4. **Removed** with `git worktree remove W`, never `--force`: git itself
   refuses an unclean worktree at the moment of removal, which covers a
   worktree that became dirty after the list. A refusal is printed with
   the worktree's name and the run goes on, exit 0. Then `git branch -d
   BRANCH`, never `-D`, so a branch git does not see as merged stays.

`--dry-run` prints the same lines with `would remove`. Each removed or
would-remove line carries the worktree's size from `du -sk`, and the
command ends with the free bytes before and after, from
`Gatehouse.Disk.free/1`. The command takes no path outside the list git
gives it, so it can touch no directory that is not a registered worktree
of this repository.

Alternative: a separate prune for ended lanes. Rejected: a second worktree prune beside this one and the daily `lagrange-seat-prune` (`testing/FR-1342`) would judge the same worktrees by two rules.

Alternative: remove by age. Rejected: age says nothing about whether the
work landed, and a lane a person parked for a week is not stale.

### D9. The orchestrator runs it, and asks before it starts a lane

`lagrange-orchestrator/references/lanes.md` gains two sentences: run `mix
gatehouse.lanes.prune` after each merged hand-back, and run `mix
gatehouse.disk prepush` before creating a lane's worktree, waiting
when it exits 75. `lagrange-reviewer/references/landing.md` step 6 names
the prune after its `worktree remove`. The prompts name an existing task,
so the `prompt_names` step of `mix precommit` holds the names. A test
reads the shipped text (`testing/FR-1061`), because a sentence an
orchestrator forgets is the incident again.

### D10. Aborted-fetch garbage is swept daily and at each seat fetch, and alerted on

- The daily `mix gatehouse.seat.prune` sweeps each registered checkout
  (`testing/FR-2067`), with the same file names and age test as the
  helper, then `git gc --auto`. The bound is 6 hours because the
  longest fetch the helper allows is 600 s, so no live fetch is ever that
  old. A bound that does not parse removes nothing: deletion fails
  closed. The role registers each lane-gate seat clone, and the lane
  prune runs only where linked worktrees exist, because a seat clone
  2..N has no work tree and `mix` there fails.
- `lagrange-seat-fetch` (`deployment/FR-2301`) is a shell helper beside
  the entry, not Elixir, because the entry is a shell script and a seat
  clone 2..N has no build to run Elixir from. The lock is `flock` on a
  file in the git directory, so it is freed with its holder and its
  fetch. Under the lock no other fetch writes into the clone, so the
  garbage files that were not there when the fetch started are its own
  and may go when it fails; a set difference, not an mtime, because a
  file written in the same clock tick as a stamp would not read as newer.
  The seat report runs it with `--no-wait` and no 5 s cut: a slow fetch
  makes one report slow (its asker gives up at 20 s, and the fetch still
  ends), which is cheaper than the garbage the cut made. Running it
  detached would keep the report fast but move the clone a report late.
- The collector measures as root (`du -sxb`, `git -c safe.directory=*
  count-objects -v`), because the steward account cannot read every seat;
  the pass decides on the bounds (`coding-loop/FR-2242`). A seat it cannot
  measure alerts.
- Bounds live in the role's defaults, one setting each, passed to the
  scripts and the pass. The Elixir and shell defaults equal them for a
  run outside the role.
- Not done: the loop's own checkouts fetch through `Lagrange.Loop.Git.run/3`
  with no kill bound, so they are not a source; the daily sweep covers
  them as registered checkouts.

## Reuse record

- `Gatehouse.Budget` (`available/0`, `reserve/1`, `cost/1`, `plan/2`) for
  the disk input, floor and bound; `GATEHOUSE_MEM_RESERVE` as the
  precedent for the environment variable.
- `Gatehouse.Tests.Lanes`' `free:` and `reserve:` seam for the test
  reading.
- `Gatehouse.HeavyRun.hold/2`, `Gatehouse.Gates.run_gate/3`, `record/4`,
  `report/2`, `Gatehouse.Result`, `Gatehouse.Catches`, `Gatehouse.Memory`
  for the status and what it must not write.
- `Gatehouse.Base.ref/1` for the base.
- `git worktree list --porcelain`, `git worktree remove`, `git cherry`,
  `git merge-base --is-ancestor`, `git branch -d`: the whole of D8.
  Rejected: reading `.git/worktrees` by hand, and shelling `rm -rf`.
- `lagrange-reviewer/references/landing.md` step 6 as the one-lane
  removal this extends; `Ops.Lanes` and `Lagrange.Loop.Worktree` were
  searched and hold no pruning.
- `Lagrange.Loop.Gate.parse/2` for the loop's side.
- `sysexits.h` `EX_TEMPFAIL` for 75; Docker's `docker info` as the daemon
  probe.
- Rejected: a daemon that watches the disk (a second process to keep
  alive for a check a run makes in milliseconds); `df` through a NIF or a
  library (`df -Pk` is on every host the gates run on).

## Enforcement

- `testing/FR-1057` to `FR-1061` are tests in `gatehouse`,
  `lagrange_loop` and `gatehouse_openspec`, with a free-space seam, a
  fixture gate, a `docker` stub on the `PATH`, and fixture git
  repositories with real linked worktrees.
- The `prompt_names` step holds the task names in the skills.
- `docs/agents/gates.md` gains a paragraph on the environment outcome,
  tagged `(check: packages/gatehouse/test/gatehouse/environment_test.exs)`.

## Risks / Trade-offs

- [Two runs pass the floor together and fill the disk] `prepush` is one
  heavy run at a time, so it does not meet itself; a `precommit`, a
  hand-back and a prepush can. The floors carry 1.5 times the footprint, the
  plan's disk bound sizes the lanes of one run, and the orchestrator
  prunes after each merge and asks before it starts a lane. A residual
  overlap is what the `environment` outcome is for: the run that loses
  ends 75, records nothing, and is not mistaken for the code's failure.
- [The prune removes a lane someone still wants] a lane is held only when
  the base holds its work or its head is on a remote branch, it is clean and
  nothing uses it, and a worktree with any uncommitted file is kept. A person who keeps a merged lane on disk for
  reference locks it (`git worktree lock`), which the prune honours.
- [A signature the probe misses] a real full-disk failure whose output
  uses another phrase stays `failed`; the table shows the output and the
  person sees the disk. Add the phrase to `Gatehouse.Environment` then.
- [`df` over-reports room] a quota or a container's cgroup limit can be
  lower than the volume's free bytes; the `EDQUOT` signature with the
  write probe covers the end, not the start. Reading a quota is left
  until a host needs it.
- [A floor refuses a commit] at under 1 GiB a commit's gate would have
  failed on a compile anyway; the refusal names the cause.

## Migration Plan

`Gatehouse.Disk`, `Gatehouse.Environment` and the budget input first (no
behaviour change), then the precondition and exit 75 in the gate runner,
then `mix gatehouse.disk`, then the prune, then the loop and the plugin
script, then the hand-back step once `mix gatehouse.handback` exists, then
the skills' text and the docs.

## Open Questions

None.
