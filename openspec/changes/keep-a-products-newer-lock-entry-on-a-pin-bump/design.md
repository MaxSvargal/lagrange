## Context

`follow_lock/1` in `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex` gives each undeclared lock entry the new ref's entry. See proposal.md.

## Goals / Non-Goals

**Goals:** a pin bump keeps an undeclared hex entry the product holds higher.

**Non-Goals:** moving the lock carry after the hand-off of `platform/FR-130`.

## Decisions

Skip an entry both locks hold from hex when the product's version is higher, as `platform/FR-108/S2` already does for a product ahead of the new ref.

## Risks / Trade-offs

- [A kept newer child does not fit the new ref's requirement] -> `mix deps.get` reports the resolution failure.

## Forward review

### Related changes

None is extended or superseded: the change amends `platform/FR-105` alone and agrees with `platform/FR-108/S2`.

### Options

Two-way door: one filter on the entries the lock carry takes, reverted alone.

### Load and time budget

One version comparison for each undeclared entry, once in a pin bump.

### Complexity

Linear in the entries of the lock.

### Resource bounds

No process, file or connection beyond the `mix.lock` write the carry already does.

### Recursion and re-entry

A second run finds the higher entry again and keeps it.

### Failure and degraded mode

A resolution that fails stops the upgrade at `deps.get` with hex's message.

### Security and tenancy

n/a: compares versions of two local lock files; no secret or tenant data.

### Public interface

`mix lagrange.upgrade` keeps its arguments; only which lock entries it rewrites changes.

### Observability

The product's `mix.lock` diff after the bump shows the entry unchanged.

### Second and third step

A product on an older pin takes the fixed task once through `LAGRANGE_PATH`.
