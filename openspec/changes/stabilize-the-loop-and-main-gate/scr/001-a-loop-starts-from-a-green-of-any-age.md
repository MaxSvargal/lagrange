# SCR-001: a loop starts from green however far green is behind the base

Status: accepted

Recommended: start from green only while green is at most `loop: [green_lag:]` commits (default 50) behind the base; past that, start from the base and say why.

## Trigger

Signature: contradiction
Criterion: coding-loop/FR-261 (S1, S2) against coding-loop/FR-290 and coding-loop/FR-279
Iterations affected: every loop and plan run on the loop host since 2026-11-10
Cost to date on this criterion: not metered per criterion; about 60 plan runs parked on one ask each

## Current text

> When a loop starts with no base given, or with the base `main` or
> `origin/main`, and the checkout has `refs/remotes/origin/green` whose
> `openspec/changes/<change>` is the same as on that base for every change
> the loop runs, the runner SHALL cut the loop's branches from
> `origin/green` and print that it starts from green. While a loop started
> from `origin/green`, the merge of a moved base before a turn
> (`coding-loop/FR-253`) SHALL merge `origin/green`, not the base

## Why the loop cannot satisfy it

MEASURED 2026-11-13 on the loop host (read-only):

- `origin/green` is `1446912e4`, committed 2026-11-09 21:24 +0700, and
  is 775 commits behind the loop checkout's `main`.
- The nightly whole proof (`lagrange-green-full.service`) failed on
  2026-11-12 and 2026-11-13: the 11-13 log names
  `tier-integration_docker-host` (an apt downgrade of `postgresql-18`)
  and the `functions_over_40` complexity ceiling. Green moves only on a
  whole pass, so it can stay behind for days.
- Plan run `abd6d877` was "Created from origin/green"; its start check
  tree is green's tree. About 60 plan runs between 2026-11-11 23:10 and
  2026-11-12 04:16 were cut from `1446912e4`.
- Before `133daf15d` (`coding-loop/FR-290`, 2026-11-12) the plan check
  diffed against the base: `git diff --name-only d8d5a7369 1446912e4`
  gives 1350 files, the "file outside the plan" findings that pushed the
  first prompt past the 220000 budget. FR-290 now diffs against the fork
  point, and start checks since have 0 findings; the stale start stays.

`Git.start_point/3` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:55-62`)
follows the text exactly: it compares only the change directory. Under
FR-261/S2 a run then never sees the base until it lands: a planner reads
code 775 commits old, writes tasks against it, and the landing rebases
onto a base whose files moved, which parks as a base conflict. The
requirement's aim, "a coder works only on proven commits", turns into
"a coder works on a tree that no longer exists", and no text bounds how
old green may be. The loop cannot both follow FR-261 and keep a plan's
evidence current.

## Fault layer

Spec

The rule has no bound, and the code implements the rule as written.

## Proposed replacement

Append to `coding-loop/FR-261`:

> The runner SHALL start from `origin/green` only while
> `git rev-list --count origin/green..<base>` is at most `loop:
> [green_lag:]` (default 50, `nil` keeps no bound). Past it the runner
> SHALL cut from the base, bring the base before a turn as
> `coding-loop/FR-253` does for any base, print that green is N commits
> behind, and record N in the loop's start event. The watch SHALL keep
> one inbox item addressed to the person while green is past the bound,
> naming N, green's commit and date, and the last whole proof's log.

Add scenario:

> `{#coding-loop/FR-261/S3}` Given `green_lag: 2` and a `main` three
> commits ahead of `origin/green` with the change the same on both, when
> a loop starts on `main`, then its branch is cut from `main`, the output
> and the start event name 3 commits, and the inbox holds one item naming
> green's commit; with `main` two commits ahead it starts from green.

## Behavior change?

**YES**

A loop that today starts from an old green starts from the base, and a
person gets an item when green stalls. A person must decide the default.

## Blast radius

coupled
Capabilities affected: coding-loop (runner start, watch inbox), deployment (the nightly proof's failure becomes visible through the item)

## Downstream regeneration required

- [ ] contract.yaml (FR-261/S3)
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (one new task; the change's 17 tasks are done)
- [ ] tests for coding-loop/FR-261

## Alternatives considered

- Bound green by age in hours instead of commits. Rejected as the only
  bound: a quiet weekend makes an old green harmless, while 775 commits
  in four days is not; commits measure what a run misses.
- Move green on a scoped proof (`deployment/FR-295`) instead of only on
  the nightly whole one. Out of this SCR: `prove-main-since-the-last-green`
  owns green's movement; this SCR only stops a loop from trusting a
  green that has not moved.
- Leave FR-261 and fix only the plan check (done by FR-290). Rejected:
  the findings went away, the stale tree did not.

## Decision

By: orchestrator
Date: 2026-11-13
Rationale: accepted as recommended, so a loop starts from green only while green is within the lag bound and from the base past it. Source: commit `0a8385012`, "Accept the parked-worktree and green-lag SCRs", 2026-11-13.
