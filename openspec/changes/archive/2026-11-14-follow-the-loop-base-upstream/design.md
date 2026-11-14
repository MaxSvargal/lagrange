## Context

`Watch.tick/2` calls `Git.fetch_base(root, base)` and then reads
`rev-parse base`. `Runner`'s base merge (`coding-loop/FR-253`) calls the
same function in a loop worktree. Today `fetch_base/2` fetches only when the
base's first segment names a remote. See proposal.md for the incident.

## Goals / Non-Goals

**Goals:** a local base branch with an upstream reaches the upstream's
commit on the next tick, without losing a local commit or a change in the
tree.

**Non-Goals:** a push of a local base; recovering a diverged base (a person
or the land decides which fork wins).

## Decisions

- D1. One function, both callers. `fetch_base/2` gains the local-branch
  case, so the watch and the runner's base merge both follow the upstream.
  Alternative: a separate call in the watch only; rejected, the runner's
  worktree would then merge a stale base.
- D2. Upstream from git. `<base>@{upstream}` and `branch.<base>.remote`
  name the upstream and its remote; a base with no upstream, a commit sha
  or a tag does nothing. A remote of `.` is not fetched.
- D3. Fast-forward only, two forms. On the checked-out branch:
  `merge --ff-only` after `status --porcelain --untracked-files=no` prints
  nothing. On a branch not checked out here: `fetch . <upstream
  ref>:refs/heads/<base>`, which git refuses for a non-fast-forward and for
  a branch checked out in another worktree; that refusal leaves the ref,
  and the worktree that has it checked out moves it on its own tick.
  Alternative: `update-ref` with the old value; rejected, it would move a
  branch under another worktree's index.
- D4. Ancestry decides. Equal or ahead: nothing. Behind: D3. Diverged: one
  stderr line `loop: base <b> diverged from <upstream>: local <sha>,
  upstream <sha>; kept local`. A dirty tree prints one line too, so a held
  base is visible in the journal.
- D5. Runner env. The merge and the ref fetch run with `Git.runner_env/0`,
  so a hook sees the runner as the actor.

Enforcement: `test/lagrange/loop/base_follow_test.exs` runs each scenario
against a temp bare remote and clone.

### Reuse record

- `Lagrange.Loop.Git.run/3` and `runner_env/0`: adopted for every command.
- `Gatehouse.Base` (`fork/2`, upstream handling for the diff base): reads
  `REF@{upstream}` but never moves a ref; not adopted, it answers a
  different question.
- `Lagrange.Loop.Land`: rebases and pushes at a land; not adopted, a
  watch tick must not push.
- The `loop_host` role's checkout reconcile
  (`roles/loop_host/tasks/repo.yml`): moves the checkout at converge only;
  not adopted, converges are rare and the watch runs every tick.

## Risks / Trade-offs

- [A diverged base stays stale until a person acts] -> the line in the
  journal names both commits on every tick.
- [A dirty checkout stays behind] -> the printed line says so; the loop
  host's converge reconciles the checkout.
