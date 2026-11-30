## Why

The train train95-1127 prepush on 178 (run `20261127T224740Z-3646604`, tree `ac602b0df`) failed with
`prepush: 0 failed, 2 skipped: affected, test.quarantine` and exit 1 (design.md `## Evidence`). No step failed:

- `packages compile alone` went red in the starter product's syntax check, `mix host.converge --dry-run --
  --syntax-check` (`ops/lib/starter.ex:52`), because the converge installs the Galaxy collections of the starter's
  `requirements.yml` (`packages/lagrange_host/lib/mix/tasks/host.converge.ex:178` and `:179`) from galaxy.ansible.com,
  which answered `HTTP Error 502: Bad Gateway`; the install raises
  (`packages/lagrange_host/lib/lagrange_host/tools.ex:65`). The stamp that skips an install lives in the generated
  tree (`packages/lagrange_host/lib/lagrange_host/tools.ex:25`), which the starter writes fresh into `tmp/starter`, so
  every starter check downloads again.
- The step reran once under `testing/FR-1349` and passed, reported `ENVIRONMENT (overload)`. A green overload rerun
  passes its gate (`packages/gatehouse/lib/gatehouse/gates/overload.ex:127`).
- But `affected` and `test.quarantine` had already been marked blocked on the first red
  (`packages/gatehouse/lib/gatehouse/gates.ex:245` to `:268`) and were never run after the green rerun. The summary
  counts them as bad (`packages/gatehouse/lib/gatehouse/gates.ex:1588`), and with no unpassed environment result the
  gate raises a red (`packages/gatehouse/lib/gatehouse/gates.ex:1630`) instead of exit 75
  (`packages/gatehouse/lib/gatehouse/gates.ex:1633`).

So one Galaxy outage turned a tree with no failing step into a red train. The approved `testing/FR-1349` says a green
rerun "SHALL not fail the gate"
(`openspec/changes/route-heavy-runs-to-the-seat-that-finishes-first/specs/testing/spec.md:121`), and says nothing of
the steps blocked behind it.

Searched first (`galaxy`, `collections`, `rerun`, `skipped`, `0 failed` over open drafts' proposals): no open draft
covers these.

## What Changes

- **`testing/FR-1599`: the starter's syntax check installs collections from a host cache.** `LagrangeHost.Tools`
  keeps installed collections in one cache per user, keyed by the hash of `requirements.yml`, and links a generated
  tree's `.collections` to it; an install with the cache current makes no request to galaxy.ansible.com.
- **`testing/FR-1600`: a step that passes on rerun unskips the steps it skipped.** When an overload rerun passes, the
  steps blocked only by it run in the same gate, before the summary.
- **`testing/FR-1601`: a red with 0 failed steps is classed environment.** A gate whose results hold no failed step,
  only steps skipped behind an environment red or a green rerun, exits 75 and names the skipped steps as environment,
  never as a red.

## Non-Goals

- Retrying Galaxy downloads; with the cache a download happens only when `requirements.yml` changes.
- The overload rerun's seat choice and ceiling (`testing/FR-1349`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1599`, `testing/FR-1600` and `testing/FR-1601`.

## Consumers

- `packages/lagrange_host/lib/lagrange_host/tools.ex`: every gate and converge that installs a playbook's collections,
  on lane-gate seats, train prepushes and host converges.
  Cost: one collections tree per requirements hash under the user's cache.
  Escape hatch: removing the cache directory makes the next install download again.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Gate runs red with 0 failed steps | 1 seen (train95-1127, 2026-11-27) | 0 |
| Galaxy downloads per starter check with an unchanged `requirements.yml` | 4 collections each run | 0 |

## Impact

- Package `lagrange_host`: `LagrangeHost.Tools`.
- Package `gatehouse`: `Gatehouse.Gates` (the blocked results after a green rerun, the summary's exit).
