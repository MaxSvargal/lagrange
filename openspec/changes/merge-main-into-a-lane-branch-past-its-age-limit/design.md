## Context

A lane is cut from `main`, works for hours or days, then pushes and
queues. `coding-loop/FR-495` keeps the push plain and never forced;
`coding-loop/FR-251` merges a moved `main` when the lander lands the
entry. Between the two the branch only ages.

## Evidence

`git for-each-ref --format='%(refname:short) %(committerdate:iso-strict)
%(ahead-behind:origin/main)' refs/remotes/origin/lane/` on dev1,
2026-11-26 about 10:30Z: 193 branches; 141 with commits ahead of
`main`; of those 73 last committed over 24 hours before, 44 over 48
hours, 47 over 300 commits behind. Behind counts over all 193: median
165, 90th percentile 1044, maximum 4352. `git log --since='2 days ago'
origin/main` counts 213 commits. Lane notes on dev1 record the same
step by hand ("trial-merge with the queue", "merge-tree before
queueing") before every queue entry.

## Decisions

**D1. Merge, never rebase.** A rebase rewrites a pushed branch and
needs a force push, which `coding-loop/FR-495` forbids. A merge commit
goes through the commit gate like any commit.

**D2. Age or distance, whichever comes first.** A quiet day moves
`main` little and a busy one by hundreds of commits; either limit alone
misses one of them.

**D3. A conflict refuses.** The lane, not the lander, resolves its
conflicts; the refusal names the paths so the lane can.

## Risks

- The merge commit runs the commit gate: on a loaded host it takes
  minutes. It runs only past the limit, once per push.
