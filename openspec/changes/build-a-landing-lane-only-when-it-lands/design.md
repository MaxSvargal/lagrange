# Design

The hand-off keeps `Worktree.checkout(..., prepare: false)` and drops
`LaneNew.clone_in/2`. `Gatehouse.OpenSpec.Land` gains one step before
`Steps.gate/4`: when the lane has no `deps/`, `LaneNew.clone_in(root, lane)`
copies the repository checkout's builds, which hold the base the lane was
just rebased on. The lane and its build go with `drop/3` as before.

## Evidence

- `df -h /` on 217, 2026-12-07 03:31Z: 4.8 GiB free of 296 GiB.
- `du -xs ~/loops/_loop/worktrees/*/*/*` on 217: 28 lanes under
  `lagrange/train`, most 3.7 to 4.7 GB, each `packages/*/_build` about
  300 MB; removing the builds of the idle ones freed 60 GB (65 GiB free).
- `ls .git/lagrange/land/queue` of `~/loops/lagrange`: 28 entries, each
  naming one of those lanes.

## Forward review

### Related changes

- `drop-a-superseded-failed-landing-from-the-queue`: a queue that drains
  holds fewer lanes; this bounds what each waiting lane costs.

### Options

Two-way door: seeding the lane from the warm store
(`Gatehouse.OpenSpec.Land.Seed`) needs a store path the lander has no
setting for; the checkout's builds are at hand and match the base after the
rebase. A hard-linked copy was ruled out: Mix rewrites its manifests in
place, so a linked lane would change the checkout's build.

### Load and time budget

One copy per landing instead of one per hand-off; the landing's compile
covers the lane's diff against the base build.

### Complexity

One `File.dir?/1` per landing.

### Resource bounds

At most one lane build per lander at a time, instead of one per queued
entry.

### Recursion and re-entry

None.

### Failure and degraded mode

A copy that fails leaves the lane without `deps/`; its gate then fails and
the entry returns as any red gate does.

### Security and tenancy

None: one repository's lanes.

### Public interface

None.

### Observability

The host's disk floor check and `du` of the train lanes.

### Second and third step

None planned.
