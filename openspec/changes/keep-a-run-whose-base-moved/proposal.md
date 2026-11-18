## Why

Prepush seats on the loop host are spent on runs that are thrown away.
Nearly half of the recent runs ended with exit 130: they were cancelled as
stale after another lane landed, often 20 to 30 minutes into a run of
about 50 CPU-minutes. A run on a base that main has passed still proves
almost everything the landing needs: the main delta touches few steps, and
the step and test keys already say which. Cancelling it throws that proof
away and pays for a whole run again.

The agents are not the bottleneck. Coder turns are not cut by limits; the
waste is the cancel policy. The draft `cancel-prepush-runs-on-a-passed-base`
would codify that policy as `deployment/FR-402`
(`openspec/changes/cancel-prepush-runs-on-a-passed-base/proposal.md:5`); this
change supersedes it.

## Evidence

- MEASURED 2026-11-16 on dev1 (orchestrator's report, prepush verdict
  rows): of the last 40 prepush runs, 19 ended with exit 130 because they
  were cancelled as stale after another lane landed, often after 20 to 30
  minutes of a run of about 50 CPU-minutes; 17 ended green and 4 red.
- MEASURED 2026-11-16 on dev1 (orchestrator's report, loop transcripts of
  24 hours): 256 coder turns, none halted on a token wall, mean 21
  minutes, p90 62 minutes.
- MEASURED 2026-11-16 in this repository at `origin/main` `5169f4fe` by
  reading `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`:
  each seat proves in its own clone (`seat_clone`), and the test pass
  store and the step key store of `cache-a-step-pass-by-its-inputs` live
  under the clone's git common directory (`Gatehouse.Tests.Store`), so a
  pass recorded on seat 1 is not seen on seat 2.
- Records: `docs/agents/measurements.md`, section
  `keep-a-run-whose-base-moved`.

## What Changes

- **A running run is kept** (`deployment/FR-408`). No start, landing or
  platform command cancels a running prepush because main moved. It ends
  and writes its verdict with the base it proved. A start that only merges
  main into the running sha is queued as that run's base refresh instead of
  superseding it (narrows `deployment/FR-318`).
- **A queued run is rebuilt on current main at admission**
  (`deployment/FR-409`). The admitted run merges the mirror's main into its
  sha in the seat clone and proves the merge, keeping its queue id; a
  waiter gets the merge's verdict. Only a conflicting merge ends it with
  exit 130 and `base conflict`, with no step run.
- **The seat clones share one pass store** (`deployment/FR-410`), so a
  re-proof reuses keys whichever seat ran the first proof.
- **A green run over an older base lands by an incremental re-proof**
  (`coding-loop/FR-485`). `mix lagrange.land` merges current main and the
  green heads, then proves the merge with one re-proof in which only the
  steps and tests whose input keys the main delta changed run. Several
  green heads go into one candidate (a merge train). A conflict gives the
  lane the base-conflict ask of `coding-loop/FR-253` and starts no run.
- **A re-proof is admitted before whole runs** (`testing/FR-1299`), so a
  landing of a few minutes does not wait behind two 50-minute runs.
- **`cancel-prepush-runs-on-a-passed-base` is superseded** (a note at the
  head of its proposal); its `deployment/FR-402` is not built.

## Non-Goals

- A speculative train (seat 2 proving lane N on top of main plus lane
  N-1). Recorded as a later stage in design D8 with its trigger.
- The seat count, the derive phase, and what a green verdict proves.
- A person's `--cancel` and `--supersede`: they still end any run.
- Runs of `main` and the nightly proof (`deployment/FR-258`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-408` to `FR-410`. `FR-408` narrows
  `deployment/FR-318/S1` and the queued supersede of `deployment/FR-386`
  for a start that only merges main.
- `coding-loop`: ADDED `coding-loop/FR-485`. It narrows the one retry of
  `coding-loop/FR-359/S2` to up to three re-proofs.
- `testing`: ADDED `testing/FR-1299`. It narrows the first come, first
  served order of `testing/FR-1239` for re-proof tickets.

## Metric

- Share of prepush runs that ended with exit 130: 19 of 40 (47.5%) on
  2026-11-16. Target under 5% over the first 40 runs after task 1.3 lands;
  falsified by a 130 row whose cause is not a person's cancel, a
  supersede by a lane commit, or a `base conflict`.
- Re-proof seconds after a base move: today a moved base costs a whole run
  (about 50 CPU-minutes, the cancelled ones after 20 to 30 minutes spent).
  Target: median re-proof wall time under 600 s, read from the landing rows
  of `coding-loop/FR-485`.
- Landings per day: baseline counted by task 3.2 from the verdict rows of
  the 7 days before task 2.2 lands. Target: higher over the 7 days after it.

## Impact

- `packages/lagrange_host`: the `loop_host` role's
  `files/lagrange-prepush` (refresh detection, rebuild at admission, the
  `base=` and `proved=` fields) and `templates/prepush.env.j2` (the shared
  store), in the app `lagrange_host`.
- `packages/gatehouse`: `Gatehouse.Tests.Store` (a store root from the
  environment) and `Gatehouse.HeavyRun.Queue` (the `reproof` class), in the
  app `gatehouse`.
- `ops`: `Ops.Land.Batch` (the re-proof and the train), in the app `lagrange_ops`.
- The orchestrator's and the lane protocol's landing text: no cancel of a
  stale run.
- Depends on `queue-heavy-runs-and-wait-on-them-by-id`,
  `run-one-prepush-per-branch-and-reattach-its-wait` and
  `land-a-batch-in-one-command`, and on `cache-a-step-pass-by-its-inputs`
  (`testing/FR-1186`, on branch `lane/step-cache`, not yet on main).
