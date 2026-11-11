## Why

The watch reads its base each tick, and the base is the local branch `main`
unless `.gatehouse.exs` names another. `Lagrange.Loop.Git.fetch_base/2`
fetches only a base written `remote/branch`, and nothing advances a local
base from its upstream, so a land pushed to the loop checkout's `origin`
never reaches the loop. On 2026-11-11 the RESHER loop kept base ff356a8 for
hours after the mirror's `main` moved to 23ed4ef, and its refusals on the
old base stayed held until a person fast-forwarded the checkout by hand.

## What Changes

- `coding-loop/FR-268`: when the base is a local branch with an upstream,
  each read of the base fetches the upstream's remote and fast-forwards the
  branch to it: by `merge --ff-only` when the checkout is on that branch and
  its tracked tree is clean, by a fast-forward-only fetch of the ref when
  the branch is not checked out.
- A local base that diverged from its upstream stays where it is, and the
  watch prints one line naming both commits. A base ahead of its upstream,
  or equal to it, is left alone.
- A base written `remote/branch` keeps today's fetch.

## Non-Goals

- No reset, no non-fast-forward merge, no push of a local base.
- No fast-forward of a dirty checkout or one with a merge in progress.
- The runner's merge of the base into a loop branch (`coding-loop/FR-253`)
  and the landing keep their own base handling.
- The host role's reconcile of a loop checkout at converge is untouched.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-268`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/git.ex` (`fetch_base/2`).
- `packages/lagrange_loop/test/lagrange/loop/base_follow_test.exs`.
- Every caller of `fetch_base/2`: the watch tick and the runner's base merge.
