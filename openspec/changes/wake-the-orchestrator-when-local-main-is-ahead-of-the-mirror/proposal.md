## Why

The owner commits specs and code to the local `main` of a repository on
the Mac, and the orchestrator is expected to pick them up each cycle and
carry them into the next train. Nothing tells the orchestrator that such
commits exist. It notices only when it happens to look, and a train cut
from the dev-server mirror's `main` leaves them out.

The loop already reads its base against an upstream, but stays silent
when the local base is only ahead:

- `Lagrange.Loop.Git.follow/2` returns `:ok` when the upstream is an
  ancestor of the local branch
  (`packages/lagrange_loop/lib/lagrange/loop/git.ex:139-140`), so the
  watch's `diverged/4` closes any `diverged:` item and opens none
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1464-1484`).
  `coding-loop/FR-318` says so on purpose: the item closes when the
  branch is "ahead only of its upstream".
- The upstream it compares with is the branch's own upstream
  (`packages/lagrange_loop/lib/lagrange/loop/git.ex:131-133`). In the owner's checkout that is `origin` (GitHub),
  not the dev-server mirror: on 2026-11-17 the Mac's `main` tracked
  `origin/main` and was 235 commits ahead of it
  (`openspec/changes/refuse-a-prepush-whose-base-and-mirror-diverge/proposal.md`).
  The mirror is the remote that `handback: [remote:]` of `.gatehouse.exs`
  names, default `server` (`testing/FR-1211`,
  `packages/lagrange_loop/lib/lagrange/loop/rehearse_on_host.ex:31`), and
  no watch code reads it.
- With `push: true`, `Lagrange.Loop.Land.follow/3` moves the local base
  to `origin`'s commit whenever the two differ
  (`packages/lagrange_loop/lib/lagrange/loop/land.ex:160-169`). With no
  checkout on the base, `swap/4` does it by `git update-ref` with no
  ancestry check (`packages/lagrange_loop/lib/lagrange/loop/land.ex:243-249`), so a local base ahead of `origin`
  would lose its commits from the branch. The watch calls it every tick
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:84`).

## What Changes

- **A local base ahead of the mirror is one item for the orchestrator
  (`coding-loop/FR-595`).** Each tick the watch fetches the mirror remote
  of `handback:` and, when the local base holds commits the mirror's
  branch lacks, records one `base_ahead` event per local head and keeps
  one inbox item keyed `ahead:<branch>`, addressed to the orchestrator
  and run through `on_wait` once, naming the count, both commits, up to
  five subjects and the next step: run the gates on the branch and carry
  it into the next train by merge. The item closes on the first tick the
  mirror holds the local head. `mix lagrange.loop status` prints it on
  one line. The check only fetches and reads.
- **The landing never moves a base past its own commits
  (`coding-loop/FR-596`).** `Land.follow/3` moves the local base to
  `origin`'s commit only when the local base is an ancestor of it; a base
  holding commits `origin` lacks stays where it is.

## Non-Goals

- Building or proving the train. The orchestrator runs the gates and
  lands; automatic trains are a separate change.
- Pushing the owner's commits anywhere. Pushes stay as the standing rules
  and `coding-loop/FR-495` say.
- Rebasing, resetting, squashing or amending the owner's commits. No
  code path of this change writes a ref of the owner's checkout.
- The divergence from the branch's own upstream: `coding-loop/FR-318`
  keeps it.
- A repository with no `handback:` section or no such remote: no check,
  no item.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-595` and `coding-loop/FR-596` (added).

## Metric

- Owner commits on a local `main` that reach a train only after a person
  points at them: no baseline; observed by the orchestrator on
  2026-11-19, not a timed measurement. Target 0.
- Ticks from an owner commit on the local `main` to an open `ahead:` item:
  target 1.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (the tick calls the check),
  `Lagrange.Loop.Git` (a read of the local base against the mirror's
  branch), `Lagrange.Loop.Land.follow/3` (the ancestry check),
  `Lagrange.Loop.Status` (one line), `Lagrange.Loop.Inbox` (used, not
  changed).
