## Context

`mix gatehouse.lanes.prune` (`testing/FR-1060`) decides with
`Gatehouse.Worktrees.plan/1` and removes with `Gatehouse.Worktrees.remove/2`.
Its report loop lives inside the mix task, so no other code can run it.
Nothing schedules it. Lane worktrees are created by
`Gatehouse.OpenSpec.LaneNew.create/3` and finished by the lander
(`Gatehouse.OpenSpec.Land`, reached by `mix gatehouse.land` and
`mix lagrange.land`). `Gatehouse.Disk` already knows the prepush floor
(8 GiB) and reads free bytes (`testing/FR-1057`). The loop's own
`ServiceUnit` writes launchd units but never enables them.

## Goals / Non-Goals

**Goals:** merged worktrees never pile up, with no step a person must
remember; the safety of `testing/FR-1060` is the only definition of
finished.

**Non-Goals:** see the proposal.

## Decisions

### D1. One prune function, three callers

Move the body of the mix task into `Gatehouse.Worktrees.Prune.run(root,
opts)`. It takes `:dry_run` and `:only` (a list of branch names; absent
means every worktree), reports through a `:report` function (default
`Mix.shell().info/1`) and returns `%{freed: bytes, removed: [path],
kept: [{path, reason}]}`. `mix gatehouse.lanes.prune` becomes a thin
wrapper with unchanged output. The landing, `lane.new` and the seat task
call the same function, so there is one verdict (`Worktrees.plan/1`) and
no caller can loosen it. `:only` filters entries after the plan has
judged them; it never widens what is removable.

Alternative rejected: each caller shells out to `mix gatehouse.lanes.prune`.
That spends a BEAM start per call and loses the structured result the
tests need. The seat task is the exception, see D4.

### D2. Landing prunes only the branches it landed

After `Gatehouse.OpenSpec.Land` finishes an entry with a merge, it calls
`Prune.run(root, only: [branch])`. The merged head is an ancestor of the
base, so `Worktrees.plan/1` already judges it removable if clean. A
prune error is caught, printed as one line and dropped: a landing's
result is the merge, not the housekeeping. Worktrees of branches landed
earlier or elsewhere are left to D3 and D4. A worktree on a remote seat
is not visible to the repository's worktree list on the lander's host,
so nothing reaches it.

### D3. `lane.new` prunes under pressure

`LaneNew.create/3` calls `Gatehouse.Disk.status(:prepush, root:
root)` before `git worktree add`. On `{:environment, :disk, _}` it runs
`Prune.run(root, [])` for all worktrees and prints the freed bytes. On
`:ok` or `:unreadable` it does nothing. The prepush floor is used because
it is the largest and a lane that cannot run prepush is the lane that
cannot land.

Risk: at 8 GiB the trigger is late; the Mac had 45 GiB free and still
held 142 GiB of dead worktrees. D4 covers that: the daily run is the
main mechanism and D3 is the backstop. Raising the floor is a separate
decision (`testing/FR-1057`).

### D4. Daily agent from an idempotent task

`Gatehouse.Seat` owns the pure parts: the registry file
`~/.config/lagrange/seat-repos`, the plist text, and the label
`dev.lagrange.seat.prune`. `mix gatehouse.seat.install`:

1. resolves the main checkout with `Worktrees.main/1` and appends it to
   the registry if absent (sorted, unique);
2. on macOS, renders the plist (`ProgramArguments`: the first `mix` on
   `PATH`, `gatehouse.seat.prune`; `WorkingDirectory`: the main
   checkout; `EnvironmentVariables`: `PATH`, `HOME`; `StartCalendarInterval`:
   04:00; `StandardOutPath` and `StandardErrorPath`:
   `~/Library/Logs/lagrange/seat-prune.log`), compares it with the file
   on disk, and only when it differs or the agent is not loaded writes
   it and runs `launchctl bootout` (ignoring "not loaded") then
   `launchctl bootstrap gui/<uid> <plist>`;
3. prints what changed, or `already installed`.

Unlike `ServiceUnit`, it loads the agent. The whole point is that no
person has to remember a second step, and the agent only runs the
prune. `--no-load` writes without loading, for tests and for a person
who wants the unit only. The `launchctl` runner and the home directory
are injectable through `Gatehouse.Config.put_override/2`, as
`Disk` does, so tests never touch the real home or launchd.

`mix gatehouse.seat.prune` reads the registry and, for each path that is
a git repository, runs `mix gatehouse.lanes.prune` there as a child
process with that path as its directory. A child process, not a call,
because each repository has its own `mix.exs`, `deps` and `.gatehouse.exs`.
A failing repository is logged and does not stop the next one. The task
exits 0 so launchd does not throttle it.

### D5. Enforcement

- `testing/FR-1340/S2` and `testing/FR-1342/S3` fail if any automatic
  caller removes an unclean or unmerged worktree.
- `testing/FR-1342/S2` fails if the install rewrites an unchanged unit.
- A test that the three callers reach `Worktrees.plan/1` and not a
  private verdict: a grep-style guard in the test of D1 that
  `Prune` is the only module that calls `Worktrees.remove/2`.

### Reuse record

| Candidate | Use |
|---|---|
| `Gatehouse.Worktrees.plan/1`, `remove/2` | Adopted unchanged; the one verdict. |
| `mix gatehouse.lanes.prune` | Its body is extracted and reused; output unchanged. |
| `Gatehouse.Disk.status/2` | Adopted for the `lane.new` trigger. |
| `Lagrange.Loop.ServiceUnit` | Not reused: it lives in `lagrange_loop`, writes a loop service and never loads. A seat needs only gatehouse. Its plist shape is followed. |
| `mix gatehouse.reap_worktrees` | Not reused: it reaps gate temporaries, a different set. |

### D6. Every landing path prunes, not only the queue

Landing is not one function. The queue's lander (`Gatehouse.OpenSpec.Land`,
`mix gatehouse.land run`) and the loop's `Lagrange.Loop.Land` reach the
base through it, but `mix lagrange.land --batch ... --push` (`Ops.Land.Batch`)
and `mix lagrange.ship` (`Ops.Ship`) merge in a throwaway tree and push
themselves, so a prune in the lander alone would miss the path the
orchestrator uses every day. Each path that moves the base calls the prune
for the branches it landed:

- the queue's lander, for an entry it lands itself;
- `Ops.Land.Batch.run/3` after a pushed batch, and `Ops.Ship.run/3` after
  its confirmed push, through `Ops.Land.prune/2`;
- not for an entry landed for its loop owner (`own`): the loop runner still
  reads that worktree after the landing and `Lagrange.Loop.Gc` removes it
  (`coding-loop/FR-026`);
- not for `mix lagrange.land` without `--push`: the base has not moved, so
  nothing is held yet.

The prune of a pushed landing finds the branch held because `git push`
moves the remote-tracking ref the plan judges against.

### D7. A Linux seat gets a systemd user timer from the host role

`packages/lagrange_host`'s `loop_host` role writes the owner's
`~/.config/lagrange/seat-repos` from the checkout rows and a user timer
`lagrange-seat-prune.timer` (default `*-*-* 04:30:00`, `lagrange_loop_seat_prune_schedule`)
whose service runs `mix gatehouse.seat.prune` in the first checkout
(`lagrange_loop_seat_prune_repo`). It follows the `lagrange-green-full` units:
templates, a `timers.target.wants` link and one `systemctl --user enable --now`
through `lagrange-as` when a unit changed. A hand-made unit is replaced. The
role test is `packages/lagrange_host/test/loop_host_seat_prune_test.exs`.

## Risks / Trade-offs

- [A prune on every landing adds git calls to the lander's critical
  section] -> it runs after the base moved, on one branch only, and its errors are caught.
- [The agent runs while a gate or a lane is mid-run] -> a worktree with
  work in progress is unclean or not on the base, and is kept; a
  worktree being created has no commits of its own yet and is kept
  (`testing/FR-1060/S4`).
- [`launchctl bootstrap` needs a GUI session] -> install prints the
  `launchctl` error and exits non-zero only for a failed write; the
  registry still holds the repository and landing and `lane.new` still
  prune.

## Evidence

- MEASURED 2026-11-17 on the Mac seat: 45 GiB free of 926 GiB, and
  `mix gatehouse.lanes.prune --dry-run` reported 142 GiB freeable across 85
  worktrees (`packages/gatehouse/lib/mix/tasks/gatehouse.lanes.prune.ex`).
- Code reading: the floor is `Gatehouse.Disk.status/2` in
  `packages/gatehouse/lib/gatehouse/disk.ex`; the single verdict is
  `Gatehouse.Worktrees.plan/1` in `packages/gatehouse/lib/gatehouse/worktrees.ex`.
