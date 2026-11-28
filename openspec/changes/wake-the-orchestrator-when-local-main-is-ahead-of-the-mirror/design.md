## Context

Each watch tick reads the base through `Git.pending/2` and `Pin.advance/4`,
then `diverged/4` keeps the `diverged:` item of `coding-loop/FR-318`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:79-84`). The
comparison is with the branch's upstream (`packages/lagrange_loop/lib/lagrange/loop/git.ex:130-157`), which in the
owner's checkout is GitHub's `origin`, not the dev-server mirror. The
mirror is the remote `handback: [remote:]` names, default `server`, read
by `RehearseOnHost.resolve/2` (`packages/lagrange_loop/lib/lagrange/loop/rehearse_on_host.ex:27-45`). `Inbox.alert/3`
opens a keyed item once and runs `on_wait` only for a new key
(`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:49-66`), which is what wakes the orchestrator.

## Goals / Non-Goals

**Goals:** the orchestrator learns within one tick that the owner's local
base holds commits the mirror lacks; nothing in the loop can drop or
rewrite those commits.

**Non-Goals:** landing, pushing or proving them; a new remote setting.

## Decisions

- **D1. The mirror is the `handback:` remote.** The check reads
  `handback: [remote:]` (default `server`) and the base branch name. No
  new key: the address already lives in that one place (`testing/FR-1211`).
  *Alternative:* the branch's upstream. Rejected: in the owner's checkout
  it is GitHub, which is pushed only on the owner's word, so the count
  would be the 235 of 2026-11-17, not what the mirror lacks.
- **D2. Fetch the one branch, then read.** `git fetch -q REMOTE BRANCH`
  updates `refs/remotes/REMOTE/BRANCH`; then
  `git rev-list --count REMOTE/BRANCH..BRANCH` and up to five subjects of
  `git log -5 --format=%s REMOTE/BRANCH..BRANCH`. A failed fetch reads the
  last fetched ref and the item's reason says the fetch failed. The check
  runs no command that writes `refs/heads/*`, the index or the work tree.
- **D3. One item, one event per head.** Key `ahead:<branch>`, addressee
  `orchestrator`, through `Inbox.alert/3`, then `Inbox.revise/3` while the
  count or head changes, as `diverged/4` does. One `base_ahead` event per
  local head records local, mirror, count and subjects. The item closes
  when the mirror's branch contains the local head.
- **D4. The reason carries the next step.** "local BRANCH holds N commits
  REMOTE/BRANCH lacks (local SHA, mirror SHA): SUBJECTS; run the gates on
  BRANCH and carry it into the next train by merge; the loop does not
  rebase, reset or push these commits". The evidence is
  `git log --oneline REMOTE/BRANCH..BRANCH`.
- **D5. `Land.follow/3` moves only by ancestry.** Before `swap/4`, it
  checks `Git.ancestor?(root, old, fetched)`; when the local base is not
  an ancestor of `origin`'s commit it returns `:ok` and moves nothing.
  `swap/4` itself is unchanged for the landing's own publish, which moves
  the base to a merge that contains it.

## Risks / Trade-offs

- [The fetch costs an ssh round trip each tick] -> one branch, quiet; the
  tick already fetches the base's upstream. A host where it is slow can
  drop the `handback:` remote from that checkout.
- [The loop host's checkouts] -> their `origin` is the mirror and they
  hold no `server` remote, so the check does nothing there.
- [The landing's push races the owner] -> D5 keeps the owner's head; the
  leased push of `publish/5` already refuses a moved `origin`.

## Migration Plan

No data change. The first tick after landing opens the item for a base
already ahead. Rollback: revert; open `ahead:` items stay until closed by
hand.

## Open Questions

None.

## Reuse record

- `Lagrange.Loop.Inbox.alert/3`, `revise/3`, `close/3`: the item and the
  wake, as `diverged/4` in `watch.ex` uses them.
- `Lagrange.Loop.Git.ancestor?/3`, `commit/2`, `run/3`: the reads.
- `RehearseOnHost.resolve/2`'s reading of `handback: [remote:]` and
  `Gatehouse.Config.section/2`.
- `Lagrange.Loop.Status`'s `diverged_lines/1` pattern for the status line.
- Considered and not used: `Git.pending/2`, which follows the upstream and
  may move the branch; this check must not move it (D2).

## Forward review

### Related changes

- `refuse-a-prepush-whose-base-and-mirror-diverge` (`testing/FR-1320`):
  refuses a prepush whose base is ahead of its upstream unless on the base
  branch itself; this change tells the orchestrator before it gets there.
- `coding-loop/FR-318`: unchanged; ahead of the upstream stays silent
  there, and ahead of the mirror is this item.

### Options

Two-way door: one read per tick and one guard.

### Load and time budget

One `git fetch` of one branch and two reads per tick; seconds.

### Complexity

Linear in the commits ahead, capped at five subjects.

### Resource bounds

At most one open item and one event per local head.

### Recursion and re-entry

None.

### Failure and degraded mode

A failed fetch keeps the last known count and says so; the tick goes on.

### Security and tenancy

No new credential; the fetch uses the remote the checkout already has.

### Public interface

Item kind `ahead`, event kind `base_ahead`, a status line `Ahead:`.

### Observability

The event stream holds each head the mirror lacked and when.

### Second and third step

When trains are built by the host, it reads the open `ahead:` item and
takes the branch into the train itself.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/git.ex:130-157`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:76-81,1309-1329`,
`packages/lagrange_loop/lib/lagrange/loop/land.ex:131-140,214-238`,
`packages/lagrange_loop/lib/lagrange/loop/rehearse_on_host.ex:27-45`.
