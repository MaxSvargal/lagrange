# SCR-004: a test-only path dependency counts as narrow whatever its `runtime:`

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; a path dependency declared `only: :test` or `only: [:dev, :test]` enters `boundary.packages`' hash as SCR-001's narrow dependency does, whether or not it says `runtime: false`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: repeat-gap
Criterion: `testing/FR-1125`
Iterations affected: 1 (task 2.0, lane `lane/speed-step-keys`, 2026-11-18)
Cost to date on this criterion: $0.00

## Current text

> For `boundary.packages` they SHALL be those, the lock, and the files of
> each path dependency the project compiles against at runtime; a path
> dependency declared `only: [:dev, :test]` with `runtime: false` SHALL
> enter only through the files the project's `mix.exs` evaluates from it
> and the files of its modules the project's `lib` names.

## Why the loop cannot satisfy it

SCR-001 narrowed the dev and test dependency so an edit in `gatehouse`
stops rehashing every package. In the tree, sixteen packages declare
`{:gatehouse, path: ..., only: :test}` with no `runtime: false`
(`lagrange_kernel`, `lagrange_engine`, `lagrange_resource`,
`lagrange_billing`, `lagrange_host` and others). Under the current text
each is a full runtime dependency, so a `gatehouse` edit still reruns
every one of them in `boundary.packages`, and SCR-001 saves nothing
where it was meant to.

A dependency limited to `:dev` and `:test` reaches the project's
compile only through what `mix.exs` evaluates from it and the modules
the project's `lib` names: `runtime:` decides whether its application
starts, not what the project's code compiles against. The narrow inputs
of SCR-001 therefore cover it with or without `runtime: false`.

## Fault layer

Spec

## Proposed replacement

> For `boundary.packages` they SHALL be those, the lock, and the files of
> each path dependency the project compiles against at runtime; a path
> dependency declared `only:` a subset of `[:dev, :test]` SHALL enter
> only through the files the project's `mix.exs` evaluates from it and
> the files of its modules the project's `lib` names, whatever its
> `runtime:`.

## Behavior change?

**YES**: a `gatehouse` edit that changes no module a package's `lib`
names and no file its `mix.exs` evaluates no longer reruns that package
in `boundary.packages`.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] specs/testing/spec.md (`testing/FR-1125` body)
- [ ] `packages/gatehouse/lib/gatehouse/project_key.ex` (the `:dev` kind)
- [ ] `ops/test/gates/static_skip_test.exs` (`testing/FR-1125/S4` with an `only: :test` dependency)

## Alternatives considered

- Add `runtime: false` to each package's `gatehouse` dependency.
  Rejected as the default: sixteen `mix.exs` edits for one rule, and the
  next package that forgets it rehashes again.
- Leave it. Rejected: `boundary.packages` keeps rerunning sixteen
  packages on every `gatehouse` edit.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; Gatehouse.ProjectKey on main still reads a dev or test path dependency as narrow only with runtime: false, and 20 packages declare gatehouse only: :test without it, so FR-1125 says whatever its runtime:, S4 covers both forms, and task 2.6 carries the code and the test.
