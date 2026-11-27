## Why

On 2026-11-26 the Lagrange mirror holds 193 `lane/*` branches; 141 carry
commits `main` does not. 73 of those were last committed more than a day
ago, 44 more than two days ago, and 47 are more than 300 commits behind
`main` (median 165, the 90th percentile 1044); `main` took 213 commits
in the two days before. A branch that old meets a train as a stranger:
its merge conflicts or turns red on what landed since, and the train
holds or bisects it (`coding-loop/FR-850`), at the cost of a gate of
about 40 minutes per red train. Lanes merge-tree against the queue by
hand before they queue because nothing does it for them.

`mix gatehouse.lane.push` (`coding-loop/FR-495`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:21`)
checks the branch name, a clean tree and a green verdict, and never
looks at how far the branch is behind `main`. `coding-loop/FR-251` merges
a moved `main` at landing time, after the branch has waited in the
queue.

## What Changes

- **A lane branch past its age limit takes `main` before it is pushed or
  queued (`coding-loop/FR-956`).** When the branch's merge base with the
  remote's `main` is older than the limit (default 24 hours, or 300
  commits behind, whichever comes first; `lane: [max_age_h:,
  max_behind:]` in `.gatehouse.exs`), `lane.push` and the lander's
  enqueue first merge `main` into the branch: a clean merge is committed
  as a merge commit through the commit gate and pushed with the branch;
  a conflict refuses the push or the queue entry and names the
  conflicting paths. A branch is never rebased or force-pushed.

## Non-Goals

- Rebasing: a pushed lane branch is never rewritten (`coding-loop/FR-495`).
- What a landing merges: `coding-loop/FR-251`.
- Deleting old branches: `coding-loop/FR-862` covers what a train pushed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-956` (added); it adds a step before the
  push of `coding-loop/FR-495`.

## Impact

- gatehouse_openspec: `Gatehouse.OpenSpec.LanePush.push/2` and
  `Gatehouse.OpenSpec.Land.enqueue/3`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`).
- `.gatehouse.exs`: the `lane:` keys, with defaults when unset.

## Metric

MEASURED baseline (`git for-each-ref` of `refs/remotes/origin/lane/` with
`ahead-behind:origin/main`, 2026-11-26): 47 of 141 unlanded lane
branches more than 300 commits behind `main`, 44 older than two days.
Target: no branch is queued more than 300 commits behind `main`, and
over three days no train is held for a conflict with a commit that
landed more than 24 hours before its entry was queued. Gate minutes
saved: one red train of about 40 minutes per conflict avoided; the
bridge log does not yet say which holds were conflicts, so task 2.1
counts them. Falsified by a queued branch more than 300 behind.
