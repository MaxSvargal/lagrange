# SCR-001: coding-loop/FR-299 keys the code by a tree a product's commit does not hold

Status: accepted
Covers: openspec/changes/pin-each-loops-inputs-at-its-start/tasks.md#4.1
Covers: openspec/changes/pin-each-loops-inputs-at-its-start/tasks.md#4.2

Recommended: accept; the key is the git commit of the loop's own dependency in a product and the package trees in Lagrange's own checkout.

<!-- Written by the agent that detected the problem (lane livefix-1125, tasks 4.1 to 4.4). -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-299`
Iterations affected: 1 (lane/livefix-1125, tasks 4.1 to 4.4)
Cost to date on this criterion: $0.00

## Current text

> keyed by content: the git tree hashes, at the loop's pinned
> commit, of `packages/lagrange_loop` and of each package it depends on
> by path

## Why the loop cannot satisfy it

The proposal names the RESHER loop as a consumer. The pinned commit is the
product's base commit, and a product holds Lagrange as a dependency:
`git rev-parse <commit>:packages/lagrange_loop` fails there (checked
2026-11-25 in `/home/dev1/loops/resher`: `packages/lagrange_loop` is not in
HEAD; its `mix.exs` takes `lagrange_loop` from the `lagrange` git dependency).
A key can not be computed and no unit could start. Design D6 also runs
`mix compile` in a checkout of the pinned commit, which in a product is the
product, where a command on main already compiles nothing of the product
(`configure/0` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`).

Tasks 4.1 and 4.3 also need the simulation world of `coding-loop/FR-307`
(`simulate-the-loop-with-a-fake-agent`, 0 of 8 tasks), and 2.1 needs it and
the modules of `split-the-runner-by-responsibility` (0 of 4 tasks).

## Fault layer

Spec

## Proposed replacement

> keyed by content: in a repository that holds `packages/lagrange_loop`, the
> git tree hashes, at the loop's pinned commit, of it and of each package it
> depends on by path; in a product, the commit its `mix.lock` at that commit
> pins for the dependency that holds the loop

## Behavior change?

**YES**

A product's loop gets a key and a built checkout.

## Blast radius

coupled
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: unchanged
- [ ] specs/coding-loop/spec.md (`coding-loop/FR-299`, a scenario of a product repository)
- [ ] design.md (D6: what the build unit checks out in a product)
- [ ] tasks.md (4.1, 4.2)

## Alternatives considered

- Build only in Lagrange's own checkout. Rejected: the RESHER loop's units
  would keep sharing one `_build`.

## Decision

By: person
Date: 2026-11-25
Rationale: as recommended. The spec gains `coding-loop/FR-299/S6` for a product repository, and contract.yaml its scenario row, which the SCR listed as unchanged.
