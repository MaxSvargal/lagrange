## Why

On 2026-11-14 the RESHER loop host ran two prepushes of one branch at once,
and a caller that lost its session lost the run it was waiting on
(design.md, Evidence). Reading `lagrange-prepush` at `9b27016` shows why:

- A start supersedes only an active run of the same branch whose sha is an
  ancestor of the new one (`deployment/FR-318`). A sibling sha, such as an
  amended commit, starts a second full run beside the first, and both hold
  a seat and the host's cores for the same branch.
- The branch is read from `prepush-<short>.branch` in `PREPUSH_LOGS`, which
  every repository of the account shares, and no file names the
  repository. Two repositories with a branch of one name are one branch to
  the check.
- A second start of the same sha deletes the running run's files: the queue
  path runs `rm -f` on its log, exit and verdict files before it enqueues,
  and the admitted path does the same before `systemd-run`. A caller that
  then runs `--wait` sees "ended without writing" or waits on a log that no
  longer holds the run's start.
- A caller that lost its session must know the short sha to wait again.
  Nothing finds the run of a branch.

## What Changes

- **One run per repository and branch (`deployment/FR-393`).** A start of
  a branch other than `main` is refused, exit 2, while a run of the same
  repository and branch whose sha is not an ancestor is queued or running;
  the refusal names the unit and the `--wait` command. `--supersede` cancels
  that run instead and starts the new one. A start of a sha that is already
  queued or running attaches to it: it prints the existing handle, exits 0,
  starts nothing and deletes nothing. The repository joins the run's files.
- **A wait survives its caller (`deployment/FR-394`).** `--wait` run again
  on an ended run returns the same exit code and the same log tail.
  `--attach [REPO] BRANCH` prints the handle of the branch's newest run and
  waits on it with `--wait`. Killing a waiting caller leaves the run going.

## Non-Goals

- `main`. A run of `main` is never refused or superseded by a start, as
  `deployment/FR-318` and `deployment/FR-386` already say; only the
  same-sha attach applies to it.
- The seat count, the queue and its admission (`deployment/FR-317`,
  `deployment/FR-361`, `deployment/FR-386`).
- Superseding by ancestry. A descendant still cancels its ancestor without
  a flag.
- A run's verdict rows (`deployment/FR-359`).

## Risks and decided questions

- **Q1. Refuse a sibling, or supersede it on its own?** Decided by this
  draft: refuse, and require `--supersede`. A sibling is often an amend
  after a red verdict, which a caller would supersede, but it is also a
  second lane pushing to one branch, whose run another caller still waits
  on. A refusal costs one rerun with a flag; a silent cancel costs another
  caller's proof.
- **Q2. Is a same-sha start an error?** No: it is a lost caller trying
  again, so it attaches and exits 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-393` and `deployment/FR-394`. They
  narrow `deployment/FR-318/S3` and `deployment/FR-386/S4` (a sibling is
  still not cancelled, and its start is now refused) and contradict
  neither.

## Impact

- `packages/lagrange_host`: the `loop_host` role's
  `files/lagrange-prepush` and a new test
  `test/loop_host_prepush_branch_test.exs` in the app `lagrange_host`.
- The orchestrator skill's prepush reference: `--supersede` and `--attach`.

## Metric

- Concurrent prepush runs of one repository and branch: 2 on 2026-11-14.
  Target 0 without `--supersede`.
- Runs whose log or exit file a later start deleted: target 0.
