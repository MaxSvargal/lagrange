## Context

`upgrade/5` reads `mix.exs` and `mix.lock`, moves the pin, fetches, runs
the upgraders, then either hands off to the new ref's task or runs
`finish/4`. `restore/6` writes the two files back and runs `deps.get`; it
is added to the steps only when a fetch or an upgrader failed, and not in
a handed-off run, which leaves the restore to the run that handed off.

Reuse record: git's own index and object store, through a temporary
index file, and the existing `restore` step's `deps.get`. New: one
snapshot at the start and one restore at the end.

## Decisions

### D1 The snapshot

Before the pin moves, the task writes the working tree to a tree object
through a temporary index:
`GIT_INDEX_FILE=<tmp> git add -A && GIT_INDEX_FILE=<tmp> git write-tree`.
This holds tracked and untracked files and skips ignored ones. The
product's own index and stash are untouched.

### D2 The restore

When the run's steps hold a failure, after the last step:

1. Write the current tree the same way and commit it with the snapshot
   as its parent tree's commit, under `refs/lagrange/upgrade/<new8>`.
2. For each path `git diff --name-status` gives between the two trees:
   a modified or deleted one is checked out from the snapshot; an added
   one is removed.
3. Run `deps.get` at the old pin, as `restore/6` does.
4. Print each restored path, the ref and
   `git checkout refs/lagrange/upgrade/<new8> -- .`.

A handed-off run leaves the restore to the run that handed off, which
now restores everything the new ref's task wrote, not two files.

### D3 Not a scratch worktree

Running the whole upgrade in a scratch worktree and copying it back on
success would leave nothing to restore, but `deps/` and `_build/` would
have to be copied, and `precommit` must run in the product's own tree.

### D4 A tree that cannot be snapshotted

A product outside git, or a snapshot that fails, runs as today and says
the restore covers `mix.exs` and `mix.lock` only.

## Enforcement

`platform/FR-349/S1` to `S3` in lagrange_gen's suite.

## Risks

- A product with large untracked files pays for hashing them once per
  run.

## Open questions

None.
