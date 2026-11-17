## Why

`mix prepush` judges every step against `Base.mirror`, the upstream of the
base branch (`testing/FR-1234`, `packages/gatehouse/lib/gatehouse/gates.ex`
around lines 776-786). `testing/FR-1234` refuses only when the local base
is BEHIND that upstream. The ahead case passes silently.

MEASURED 2026-11-17 on the Mac, trains `land-1117c` and `land-1117d`: local
`main` tracked `origin/main` (GitHub, pushed only on the owner's word), and
local `main` was 235 commits ahead of it. Every step therefore judged a diff
of 235 commits that the mirror did not hold. `loop.rehearsal`
(`ops/lib/loop_rehearsal.ex`, `judge/2`) demanded rehearsals for about 10
changes that the landing never touched, and went red. The same step run
alone used base `main` and passed. Two trains went red this way and each
cost about 70 minutes of a seat. A refusal in under 10 s would have cost
10 s.

The measurements and their sources are in design.md, `## Evidence`.

## What Changes

- **A divergence refusal.** After the fetch of `testing/FR-1234` and before
  any step, a prepush compares the local base commit B with its upstream
  commit U by ancestry. It refuses when B is ahead of U, or when B and U
  diverge, unless the checked-out branch is the base branch itself (the
  commits ahead are then the landing).
- **A message that fixes it.** The refusal names both refs, both short
  shas, the commit counts each way and the command: a fetch and a
  fast-forward when B is behind, `git branch --set-upstream-to=<remote>/<branch>`
  when the upstream is not the remote the landing pushes to.
- **An explicit way through.** `GATEHOUSE_MIRROR_AHEAD_OK=1` lets an ahead
  base run, with a warning line that names the counts, for the owner who
  holds main ahead of its mirror on purpose.

## Non-Goals

- The behind case: `testing/FR-1234` refuses it today and
  `testing/FR-1316` refreshes it inside the seats. Both stay as they are.
- A base branch with no upstream: still used as today, "no mirror".
- Choosing the upstream for the owner: the gate names the command, it does
  not change the git configuration.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1320` (added), extending `testing/FR-1234`.

## Metric

- Minutes a red prepush spends on steps judged against a mirror that
  differs from the base: 70 min a train today (2 of 2 trains on
  2026-11-17); target under 10 s to a refusal naming the cause
  (`testing/FR-1320/S1`). Falsified by one prepush with a base ahead of
  its mirror that starts a step.
- A prepush whose base equals its mirror: unchanged; the check adds no
  fetch (`testing/FR-1320/S5`).

## Impact

- gatehouse: `Gatehouse.Base` (the ancestry check beside `mirror/2`),
  `Gatehouse.Gates` (the refusal before `run_steps`).
- No product edit: every product's `prepush` gets it with the package.
