# SCR-001: neither product builds against this branch, so task 3.1 cannot run as written

Recommended: accept: task 3.1 runs each product against its own Lagrange pin with this change's commits applied, in a scratch checkout.

Status: accepted

## Trigger

Signature: contradiction
Criterion: tasks.md 3.1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Point Axonn and Reelsberry at this branch by path in scratch checkouts,
> run each product's browser suite and open its sign-in, settings and
> (Axonn) Studio pages, and record every `Refused to` console message.

## Why the loop cannot satisfy it

Both products pin a Lagrange commit about 700 commits behind this
branch's base (`c30956dd0`): Axonn `9a169552a`, Reelsberry `e4140c0bd`
(the latter not an ancestor of `c30956dd0`). With `LAGRANGE_PATH` naming
this branch, Axonn's `mix compile` in a scratch worktree stops before any
code compiles:

> * lagrange_platform (.../lagrange-wt/shell-csp/packages/lagrange_platform)
>   the dependency is not available
> * ash_oban (Hex package)
>   the dependency does not match the requirement "~> 0.10", got "0.8.14"

`lagrange_platform` no longer exists on this branch, and the packages
need dependency versions the products have not locked. Making a product
build against the branch is that product's Lagrange bump, which is
neither this change's work nor a scratch edit. A browser run against the
branch as written therefore measures nothing about the policy.

## Fault layer

Task

The requirement and its scenarios are unaffected: they are graded in the
web kit's own suite. Only the consumer check in task 3.1 names a build
that cannot exist today. The caller asked for an SCR whenever a task
cannot be done as written.

## Proposed replacement

> 3.1 (attended) In a scratch Lagrange worktree at each product's pinned
> commit, apply this change's library commits, point the product at it by
> `LAGRANGE_PATH` in a scratch worktree of the product, run its browser
> suite (Axonn) or web suite (Reelsberry, which has no browser suite),
> open its sign-in, settings and (Axonn) Studio pages, and record every
> `Refused to` console message. The rest of the task is unchanged.

## Behavior change?

**NO**

No Lagrange behaviour changes in task 3.1. The ported commits are the
same library diff; the pin only supplies the rest of the framework the
product was built against, so a violation seen there is one the product
will see when it bumps past this change.

## Blast radius

contained
Capabilities affected: web-shell

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/web-shell/spec.md
- [x] tasks.md (3.1's wording, by the owner)
- [ ] tests for web-shell/FR-434

## Alternatives considered

- Bump each product to this branch first. Rejected: a 700-commit bump
  with dependency upgrades is product work this change must not do, and
  its own failures would hide the policy's.
- Skip 3.1 until the products bump. Rejected: the design's first risk
  is a product page breaking on release; the pin run finds those hosts
  now.

## Decision

By: orchestrator
Date: 2026-11-09
Rationale: Accepted as proposed under perm 1 of
~/.claude/standing-permissions.md: the text narrows task 3.1 to a
build that exists, and no Lagrange behaviour changes.
