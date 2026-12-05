## Why

A rerun of `mix prepush` on 217 ran test files that had already passed on
an unchanged tree. Two causes, measured on 2026-12-05:

- **Passes are written only when the suite ends.** `Gatehouse.Tests.Recorder`
  records passes in `finish/1`, on `{:suite_finished, _}` of a run that was
  not interrupted (`packages/gatehouse/lib/gatehouse/tests/recorder.ex:99`). A run that is stopped, killed, refused by its gate or cut
  short by a stop-at-first-red records no pass at all, however many files it
  finished. `testing/FR-003` says so ("an interrupted run SHALL NOT be
  recorded as a pass").
- **The store on the loop host is split three ways.** Since
  `GATEHOUSE_PASS_STORE` (2026-12-03), prepush writes to
  `/srv/git/lagrange.passes/lagrange-test-passes` (14 passes), while the
  `deployment/FR-263` links of the prepush and lane-gate seats
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`)
  still point at
  the plain `/srv/git/lagrange.passes/passes` (93415 passes), and the loop
  checkout `~/loops/lagrange` and its slot worktrees keep their own real
  `.git/lagrange-test-*` directories (100511 passes). A pass recorded in one
  place is not seen by a run reading another.

The owner, 2026-12-05 (translated): "Yes, draft it and do it now. Whether
the run failed as a whole does not matter, the passed ones must be
recorded. New shifts must not affect it; any branch can count already
passed tests." The owner's answer is the person's approval of this change.

A key is the hash of the file's closure contents (`testing/FR-003`), not of
a branch or a commit, so one store per repository is all "any branch" needs.

## What Changes

- **`testing/FR-2045`: a file's pass is recorded once the file is done.**
  The recorder records a file a second after its last test module finished,
  when every module the file defines is loaded and finished, at least one of
  its tests passed and none failed. A run that stops later keeps it. A file
  this run recorded that fails afterwards loses the pass and is not reported
  as a closure miss; a pass recorded before the run still is.
- **`testing/FR-003`** narrows "an interrupted run SHALL NOT be recorded" to
  the files that run did not finish.
- **`deployment/FR-263`: one store per repository, under the setting's
  names.** A new helper `lagrange-pass-links CLONE SHARED` links each of the
  clone's six stores, named from its `tests: [store:]` (`lagrange-test-*`
  for Lagrange, `axonn-test-*` for Axonn), to SHARED's plain entries, and
  turns SHARED's entries under the setting's name (the ones
  `GATEHOUSE_PASS_STORE` writes) into links to the plain ones, merging any
  real directory first. `lagrange-prepush` and `lagrange-lane-gate` call it
  instead of their own loop, and the converge runs it on each account's loop
  checkout, whose slot worktrees share its git directory.

## Non-Goals

- Recording a pass of a single test. The unit stays the file and its key.
- Changing what a key hashes. A closure change still reruns the file.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/recorder.ex`, `store.ex`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-pass-links`
  (new), `lagrange-prepush`, `lagrange-lane-gate`, `tasks/checkouts.yml`,
  `tasks/repo.yml`.
- `testing`: `testing/FR-2045` added, `testing/FR-003` modified.
  `loop-host`: `deployment/FR-263` modified.
