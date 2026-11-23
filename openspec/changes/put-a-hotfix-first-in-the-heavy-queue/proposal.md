## Why

The heavy queue admits the oldest admissible ticket
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:1274`, `next/1`); priority classes are a non-goal of
`queue-heavy-runs-and-wait-on-them-by-id`. A production hotfix waits behind
every full run queued before it.

## Evidence

- 2026-11-23, host 217: the Axonn hotfix prepush was refused busy (exit 75)
  and then queued behind other heavy runs; the orchestrator retried from a
  shell loop. The hotfix ran three prepushes that day, each queued.

## What Changes

- **A hotfix ticket is admitted first (`testing/FR-1499`).** `--hotfix` on a
  prepush (local or remote) marks its heavy ticket. The queue admits the
  oldest admissible hotfix ticket before any other ticket. Running runs are
  not stopped.
- **One hotfix per repository at a time.** A second hotfix ticket of the
  same repository supersedes a queued one of an ancestor sha, as a branch's
  tickets do (`testing/FR-1325`), and otherwise queues behind it.
- **It is visible.** `status` marks the ticket `hotfix`, and each hotfix
  admission is counted in the week's metrics.

## Non-Goals

- No preemption of a running run.
- No priority classes beyond one.

## Capabilities

### New Capabilities

- `testing/FR-1499`: a hotfix ticket is admitted first.

## Impact

`packages/gatehouse` (heavy queue tickets and admission, the prepush and
remote prepush options, status).
