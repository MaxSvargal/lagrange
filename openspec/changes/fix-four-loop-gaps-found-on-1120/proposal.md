## Why

On 2026-11-20 four gaps in the loop host cost RESHER's dev1 loop a run of
nine CPU hours and blocked a Lagrange train (design.md, Evidence):

| # | Evidence (MEASURED 2026-11-20) | Already covered by | Gap | Where it lands |
|---|---|---|---|---|
| 1 | RESHER run `ac03ae0f`: "check passed", then the commit-msg hook refused the task commit ("the message holds Cyrillic on line 1"); the unit exited 1 and the watch reaped the run `failed`, "no answer resumed it", after about 9 h of CPU | `coding-loop/FR-237` picks the subject; nothing handles a refusal | `Runner.close/6` matches `{:ok, sha}` on every commit, so a refused commit raises and loses the run | `coding-loop/FR-606`, `coding-loop/FR-607` |
| 2 | `mix lagrange.loop release --force CHANGE` refused in the server's detached `~/loops/resher` | fixed in code by `2293a06c9` (2026-11-19), tested under `coding-loop/FR-241/S5` | the requirement still says both commands refuse on a detached `HEAD`, and RESHER's lock pins `80f15b1a`, before the fix | `coding-loop/FR-241` |
| 3 | train-1120 commit `e8dd12dc1` rehearsed seven changes by hand: `rehearse --stale` skipped each one with no `rehearsal.txt`, and `loop.rehearsal` rejected them as missing | `coding-loop/FR-389` derives the set the step rejects, judged against the resolved base | the selection of missing records depends on the base the command resolves, so a run against another base misses them | `coding-loop/FR-608` |
| 4 | RESHER run `237ff35e`: a green check, then `orphaned owner=PID`, then `reaped ... to=failed` | `coding-loop/FR-015` restarts a change only while every loop of it was orphaned | a run with an earlier finished loop stays failed and its checked tree is lost to the next restart | `coding-loop/FR-381` |

## What Changes

- **A refused commit parks the run (`coding-loop/FR-606`).** When the
  repository's hook refuses any commit the runner makes in a run's
  worktree, the runner keeps the checked tree under the run's ref and
  parks the run with an ask naming the hook's reason and the two ways
  out, instead of raising. An answer `subject: TEXT` commits the kept
  tree with that subject and closes the task without a coder turn while
  the base has not moved; any other answer resumes the coder with the
  answer and the reason.
- **The loop drops a subject the hook would refuse (`coding-loop/FR-607`).**
  A subject from the task's `{subject:}` marker or from the closing note
  that holds a character outside printable ASCII is dropped, and the
  commit takes the change's title followed by the task id. The dropped
  text is recorded in the `closed` event. A lane's `--subject` stays as
  given.
- **A forced release needs no branch (`coding-loop/FR-241`, MODIFIED).**
  The requirement now says what the code does since `2293a06c9`:
  `release --force` works from a detached `HEAD`; `claim` and a plain
  `release` still refuse there.
- **`rehearse --stale` covers every missing record (`coding-loop/FR-608`).**
  In the workspace, `mix lagrange.loop rehearse --stale` selects, besides
  the set of `coding-loop/FR-389`, every open change that is not a draft
  and has no `rehearsal.txt`, whatever base it resolves.
- **An orphaned run resumes once (`coding-loop/FR-381`, MODIFIED).** A
  running run with no ask whose loop was orphaned and whose worktree
  exists is parked with its tree kept and an ask naming the owner that
  ended, not failed. The watch answers that ask once, in a process of its
  own, and starts no other loop of the change meanwhile. A run already
  resumed this way waits for a person when it is orphaned again.

## Non-Goals

- Raising RESHER's `lagrange` pin past `2293a06c9`. That is a lock
  change in the product repository, the orchestrator's to make; this
  change touches no product repository.
- Choosing the subject's sources. `coding-loop/FR-237`, held by
  `fix-three-product-lane-tooling-defects-found-on-1115`, owns them; this
  change only drops a candidate that holds a character outside ASCII.
- Reading the product's commit-msg configuration to decide which
  characters a subject may hold. The guard is ASCII for every product.
- Reusing a green check when an answer resumes a run. `coding-loop/FR-526`
  reuses only a red one, and the resume runs the check again.
- The base note of `coding-loop/FR-390` and the package default
  `Lagrange.Loop.Rehearsal.stale/1`, which product loop hosts run. Only
  the workspace's selector changes.
- Why the base differed between the person's run and the gate's in
  train-1120. The superset makes the outcome independent of it.

## Risks and decided questions

- The first `rehearse --stale` after this lands writes about 125 new
  records in one turn (design.md, D4). Each later change of the loop's
  accounting rewrites them with the 233 that exist today, as
  `coding-loop/FR-351` already does.
- A person answering `subject: TEXT` with a subject the hook refuses
  parks the run again with the new reason; nothing loops on its own.
- An orphaned run's resume costs one coder turn and one check; a second
  orphan waits for a person, so a host that keeps killing its loops
  spends at most one turn per run (design.md, D5).
- Open questions for the person are in design.md, Open questions.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-606`, `coding-loop/FR-607` and
  `coding-loop/FR-608`; MODIFIED `coding-loop/FR-241`.
- `loop-resources`: MODIFIED `coding-loop/FR-381`.

## Impact

- `packages/lagrange_loop`, the app `lagrange_loop`:
  `Lagrange.Loop.Runner` (`close/6`, the stable-part and revert commits,
  `answer/4`), `Lagrange.Loop.Worktree` (`commit_task/3` passes the
  guard), `Lagrange.Loop.Reap` (the orphan park), `Lagrange.Loop.Watch`
  (the one resume and the start hold), `mix lagrange.loop answer`
  (`--by rule:orphaned`).
- `packages/gatehouse_openspec`, the app `gatehouse_openspec`:
  `Gatehouse.OpenSpec.TaskCommit.message/3` (the `:ascii` option).
- The workspace app `ops`: `Ops.LoopRehearsal.pending/2`.
- The loop host only. No product repository, resource, attribute or
  migration changes; the run states and event kinds stay the ones that
  exist.

## Metric

- Runs lost to a refused commit after a passed check: 1 on 2026-11-20
  (`ac03ae0f`). Target 0; each refusal is a waiting run with the hook's
  reason.
- Changes rehearsed by hand after `rehearse --stale` on a train: 7 on
  2026-11-20. Target 0.
- Orphaned runs reaped `failed` while their worktree existed: 1 on
  2026-11-20 (`237ff35e`). Target 0 on the first orphan of a run.
