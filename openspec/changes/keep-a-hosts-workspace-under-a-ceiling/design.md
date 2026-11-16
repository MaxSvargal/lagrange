## Context

`Lagrange.Loop.Gc.plan/2` reads the loop store's loops for the repo and
offers `{:worktree, path}` only for `ended` loops with a recorded
worktree; a `loop/` branch the base holds is offered as `{:branch, name}`
but its worktree, if unrecorded, stays. `Gatehouse.Handback.trial/5`
names its worktree `gatehouse-handback-<os pid>-<n>`, and
`gate-worker.sh` keeps one `gatehouse-shadow-<key>` per checkout key.

## Decisions

### D1. Git is the source, the store a hint

gc lists `git worktree list --porcelain` and takes every worktree on a
`plan/` or `loop/` branch. The store says which runs are live and which
worktrees are in use by a `waiting` or `stalled` task run (SCR-002); those
are kept and listed as `parked`, whatever their cleanliness or age.

### D2. Liveness from the unit first

A loop started under systemd records its unit name; live means
`systemctl --user is-active` answers `active`. `kill -0` remains for runs
without a unit, such as an attended run on a laptop. The case of
`4c7f853d` is a fixture.

### D3. The attic ref

Before a TTL removal, `git stash create` style plumbing writes the dirty
tree as a commit on `refs/loop-attic/<branch>`, so a person can recover
it; gc lists attic refs older than 30 days for deletion by
`gc --attic`, never on its own.

### D4. Owner pid in the handback name

A trial worktree whose embedded OS pid is not alive is reaped; a shadow
is reaped when its `.git` file points at a missing checkout or its
mtime is older than 2 days. Both go through the gc removal of
`coding-loop/FR-352`: files of another loop account are removed through
`lagrange-as`, and a trial or shadow that still holds a file nobody can
remove is kept and reported.

### D5. The host side is role work

Per the host rule that every server step is a role, the tmpfiles rules,
the timer and the journald drop-in live in the `loop_host` role, and
converge is idempotent.

The `/tmp` rule is `d /tmp 1777 root root 3d` with `x` lines for the
kept entries. It sorts before the distribution's `tmp.conf`, whose
`D /tmp` line then yields to it. The rule is installed on loop hosts
only: a host that is not a loop host keeps the distribution's no-age
default. The 1-day rules for `/tmp/gl-*` and `/tmp/loop-base-*` stay
(SCR-003).

## Risks

- A TTL that is too short removes a worktree a person is reading. The
  attic ref keeps the content and the branch stays; the default of 3 days
  is longer than any measured parked run.
