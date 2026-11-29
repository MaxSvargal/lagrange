## Context

`approve/2` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1517`
reads the drafts at `HEAD`, decides each one through
`Lagrange.Loop.Decide.decide/4` (`coding-loop/FR-206`), then runs
`gatehouse.openspec.approve ... --commit`. That commit goes on whatever
`HEAD` is checked out, and nothing pushes it.

On a loop host that `HEAD` is detached. The loop play checks out the
mirror's row branch with `git checkout --detach` whenever the worktree is
clean (`deployment/FR-253`, `repo.yml:69`), and an approval commit leaves
the worktree clean. So the next converge moves `HEAD` away, and the commit
is left in the reflog only. On 2026-11-22 this happened to three approvals
in `~/loops/resher` (proposal, Evidence).

The watch's tick reads changes at `base^{commit}` in its own detached view
(`Watch.view/3`), so it never started those changes. But `Status.approved/1`
and `Orchestrator.approved/1` pass the checkout root to
`Watch.approved/1`, which reads the checkout's tree. Both listed the three
changes as approved.

## Goals / Non-Goals

Goals: an approval made on a detached `HEAD` reaches the mirror, or is
refused before anything is written. A commit only a detached `HEAD` holds
survives a converge. The approved lists show the base.

Non-goals: see the proposal. The build lock wait is `coding-loop/FR-509`.

## Decisions

### D1. Detached means "not a person's branch"

The rule keys on `git symbolic-ref -q HEAD` failing, not on a host name or
a path. Every checkout a loop host keeps is detached (`deployment/FR-253`),
and so is every prepush clone. A person's checkout on a branch keeps
today's behaviour. Alternative rejected: a `loop_host: true` setting in
`.gatehouse.exs`. It would be one more thing to forget on a new host, and a
detached `HEAD` loses a commit on any host.

### D2. The push remote is the base's remote

The base comes from `Gatehouse.Base.ref/1`. When it names a remote
(`origin/main`), that remote is the one. When it is a local branch with an
upstream, the upstream's remote is the one. Otherwise there is no remote,
and approve refuses (`coding-loop/FR-732`). The check runs before the first
`decide`, so a refusal records no decision and writes no file.

### D3. The commit, the branch, the push and the way back

In this order:

1. Remember `was = HEAD`.
2. Decide and commit as today.
3. `git branch approve/<sha8> HEAD`, where `<sha8>` is the approval
   commit's first 8 hex digits. The name is unique per commit and needs no
   counter.
4. `git push REMOTE approve/<sha8>:refs/heads/approve/<sha8>`, with no
   force.
5. `git checkout -q --detach was`, so the checkout is clean at the
   mirror's commit again and the next converge sees nothing new.

The output's last lines are:

```
approved: NAME... in COMMIT
pushed: approve/<sha8> to REMOTE
lands when: mix gatehouse.land enqueue approve/<sha8> --change NAME runs in a landing checkout after `git fetch REMOTE`
```

Step 5 runs after a failed push too. The local branch then holds the
commit, and the output prints the push command to retry in place of
`pushed:`, and exits 1. The decisions stay recorded: a second `approve`
would be refused as already applied (`coding-loop/FR-206`), and the retry
is the push alone. This is what "never only on a detached `HEAD`" costs:
one local branch, which `deployment/FR-253` already leaves alone.

Alternative rejected: committing straight onto the remote's `main`. That
skips the queue and its gates (proposal, Non-Goals).

### D4. The approved lists read a base view

`Watch.approved/1` gets a sibling, `Watch.approved_on_base/2`, which takes
the root and the base and reads a view of the base's commit. The view lives
in its own worktree named `status`, not in the watch's `watch` worktree, so
a `status` call never checks out a commit under a running tick. It reads
the local ref of the base as the watch last fetched it, and fetches
nothing: `status` stays read-only and fast (`coding-loop/FR-509` keeps it
off the build lock).

`Status.approved/1` and `Orchestrator.approved/1` call it. A change the
checkout's tree holds approved and the base does not is listed after the
approved rows as `NAME: approved here at SHA8, not on BASE`, where `SHA8` is
the checkout commit that approved it, and is never in the start order.
When `HEAD` is the base's commit, the checkout read is skipped.

The tick itself already reads the base. `coding-loop/FR-731/S3` pins that
down, so a later refactor of `view/3` cannot start a change from the
checkout's tree.

### D5. The converge keeps what only a detached `HEAD` holds

In the play's detach step (`repo.yml:69`), before `git checkout --detach`:
when `HEAD` is detached and `git for-each-ref --contains HEAD refs/heads
refs/remotes refs/tags` prints nothing, the play runs `git update-ref
refs/kept/<sha12> HEAD` and prints `warning: ACCOUNT's checkout PATH held
commit SHA12 (SUBJECT) on a detached HEAD only; kept as refs/kept/<sha12>`.

`refs/kept/` is outside `refs/heads`, so `deployment/FR-253`'s "creates no
local branch" still holds, and the kept commit does not count as a local
branch that blocks a later move. Under check mode the play writes no ref.

Alternative rejected: leaving such a checkout where it is, like a dirty
one. The loop would then run on old code until a person looked, which
`deployment/FR-284` exists to prevent.

### D6. Failure cases

- **The push is refused** (a protected name, no access): D3's retry line,
  exit 1, the commit on the local branch, the checkout back at `was`.
- **The remote is down**: the same, and the push retry line names the
  remote.
- **Approve dies between the commit and the branch**: the commit is on the
  detached `HEAD` only. The next converge keeps it under `refs/kept/` (D5)
  and names it.
- **Two approves at once in one checkout**: the second one's `decide` of
  the same draft is refused (`coding-loop/FR-206`), and its other drafts
  get their own commit and branch. The build lock already runs them one at
  a time (`coding-loop/FR-509`).
- **A base with no remote on a person's branch**: not detached, so today's
  local commit, no refusal.

## Reuse record

- `Lagrange.Loop.Git.run/2` and `run!/2` for every git step. No new git
  wrapper.
- `Gatehouse.Base.ref/1` for the base, `Lagrange.Loop.Watch.view/3` with a
  `:name` option for the base view.
- `Lagrange.Loop.Decide.undecide/2` is already called when the commit
  fails. Nothing new there.
- The play's existing detach shell step gains the kept ref. No new task
  file.

## Enforcement

- `coding-loop/FR-730` and `FR-732` are tested in
  `packages/lagrange_loop/test/lagrange/loop/approve_detached_test.exs`
  against a fixture repository with a bare remote.
- `coding-loop/FR-731` is tested in
  `packages/lagrange_loop/test/lagrange/loop/approved_on_base_test.exs`.
- `deployment/FR-523` is tested in
  `packages/lagrange_host/test/loop_host_checkouts_test.exs`, next to
  `deployment/FR-253`.

## Risks / Trade-offs

- **Branches pile up on the mirror.** One `approve/<sha8>` per approval.
  Landing deletes nothing today. A landed `approve/*` branch whose commit
  `main` contains is safe to delete, and the steward's branch sweep can
  take that up. Until then they are cheap refs.
- **The base view costs a worktree checkout per `status`.** Its cost is
  not measured yet. Task 4.2 measures it, and if it makes `status`
  noticeably slower the view reads the tree with `git ls-tree` and `git
  show` instead.
- **The `refs/kept/` warning repeats.** It is printed only when the ref is
  written, and the ref then holds the commit, so a second converge prints
  nothing.
