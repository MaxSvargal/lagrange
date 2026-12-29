## Context

A site is served from the workspace itself (`:root`) until its first publish into a slot, or from
slot `"a"` or `"b"`, a detached worktree that holds one commit
(`packages/lagrange_hosting/lib/lagrange/hosting/slots.ex`). Only `:root` compiles the working tree,
so only `:root` breaks on conflict markers. `ProvenVersion` records the proven commit and already
has the marker test, as a private function.

## Best practices applied

- Serve the last known good version when the new one cannot start.
- Reuse the mechanism that exists: a slot already runs one commit beside the workspace.
- Keep one place for the decision, so no caller of a start or a stop has to know about merges.

## Decisions

### D1 The stand-in runs in slot `"a"`

Slot `"a"` listens on the sandbox's service port, as the root does, so the address and the routes
stay. `Slots.free(:root)` is `"b"`, so no publish uses `"a"` while the root serves. `.slots/serving`
is not written: the root still serves, and the next start returns to it. A second platform file,
`.slots/standing`, holds the commit that stands in.

Rejected: checking the proven commit out into the workspace, which would discard the person's
merge; and `git merge --abort`, which `design/FR-007/S3` forbids for the same reason.

### D2 The decision sits in `MaterializedApp`, for `:root` only

- `start(record)` asks a new module, `Lagrange.Hosting.StandIn`, whether the merge is held. When it
  is, the commit is checked out with `Slots.checkout/3`, seeded with `Publish.Candidate.seed/4`
  (`:reload`, from `:root` to `"a"`, so the start is no cold compile) and started in slot `"a"`.
- `stop(record, :root)` stops the stand-in too and removes `.slots/standing`. `restart/1` and
  `Candidate.stop_previous/3` go through it, so a first publish leaves no process behind.
- `probe/1`, `ensure_started/1`, `log_tail/2`, the build reading and `StartRepair`'s log read look
  at the slot that runs: `"a"` while `.slots/standing` exists.
- `ensure_started/1` and `probe/1` answer `:restart` when a stand-in runs and no marker is left.

### D3 Which commit

`proven_commit_sha` of the environment. When it is nil or not in the repository, `HEAD`: a merge in
progress has not moved it, so it is the last commit without the markers. When neither can be
checked out, the root starts as it does today, and `sandbox/FR-304` settles the failure.

### D4 What the person sees

`SiteFacts.read/2` gains `open_merge: %{commit: sha, paths: [path]} | nil`. The platform draws no
page: a product shows it and links the paths to its file view.

## Risks

- An application that is already running when the merge opens recompiles the working tree through
  its own code reloader. Only a start or a restart is covered here.
- The per-minute check leaves an answering application alone (`sandbox/FR-284/S3`), so after a
  resolved merge the site returns to its workspace at the next build, publish, wake or restart.
- A sandbox already settled `failed` is not started by this change (`sandbox/FR-304/S4`).

## Forward review

### Related changes

No open change touches a site's slots or its merge. This change depends on archived behaviour: a
proof over a resolved merge records its version (`sandbox/FR-346`), an application that does not
answer is started again (`sandbox/FR-284`), and one that never answers settles its sandbox as
failed (`sandbox/FR-304`).

### Options

Two-way door: the only stored state is the platform file `.slots/standing`. Reverting the change
leaves a file nobody reads and a slot `"a"` that the next publish checks out again.

### Load and time budget

A start or a restart of a root-served site adds one read of the merge state. While a merge is open
it also reads the conflicted files, and one start pays a checkout of the proven commit and the copy
of the build that a publish pays. No measured baseline: no sandbox was started for this review.

### Complexity

Linear in the conflicted files of one merge, a handful.

### Resource bounds

One application process, in slot `"a"`, in place of the root's, so a site never runs two. One
detached worktree, the one the first publish uses. After a crash the file and the worktree stay,
and the next start or stop settles both.

### Recursion and re-entry

Starting the stand-in calls the slot start, which never asks for a stand-in: the decision is made
for `:root` only.

### Failure and degraded mode

When neither the proven commit nor `HEAD` can be checked out, the root starts as it does today and
`sandbox/FR-304` settles the failure. A stand-in without a `mix.exs` reads as nothing to start.

### Security and tenancy

The commit comes from the site's own repository and environment. `SiteFacts.read/2` checks no
rights, before and after this change: its caller has read the environment under its own actor, and
`open_merge` adds file paths to facts that already pass through that caller.

### Public interface

`SiteFacts.read/2` gains the key `open_merge`, `nil` without a merge. Nothing is renamed or
removed, so a product that ignores the key behaves as before.

### Observability

`open_merge` in the site facts names the commit that stands in. The state of the site and its
health check stay the ones of `sandbox/FR-284`.

### Second and third step

A merge that opens under a running application still recompiles there; covering it means stopping
the root when the merge opens. A product can show the paths of `open_merge` beside its file view.
