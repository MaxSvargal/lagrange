# SCR-001: tasks 2.1 and 2.2 move and read the pin outside `mix lagrange.upgrade`

Status: accepted

Recommended: accept; task 2.2 moves a product by `mix lagrange.upgrade TAG` (no second pin command), and task 2.1 reads the ref from the root `mix.exs` source, inside `lagrange_source/1` when present.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `pin-products-to-a-stable-release-tag` tasks 2.1 and 2.2
Iterations affected: 0 (found while drafting `let-a-product-lane-use-its-own-kit-checkout`, 2026-11-16)
Cost to date on this criterion: $0.00

## Current text

> 2.1 Add a precommit step for products that fails when the Lagrange
> dependency is not a `stable-*` tag, naming the newest tag.

> 2.2 Write the move as one commit by `mix lagrange.pin.move TAG`
> changing the pin and lock only.

and the proposal's "Moving to a newer tag is one commit that changes the
pin and the lock and nothing else".

## Why the loop cannot satisfy it

`mix lagrange.upgrade <ref>` (`platform/FR-075`) already moves the pin and
the lock together, and it runs the upgraders between the old and the new
ref (`lagrange_kernel.upgrade`). A tag that carries an upgrader cannot be
reached by a pin-and-lock-only commit without leaving the product
unmigrated, so a second command either duplicates the upgrade or skips
it. `let-a-product-lane-use-its-own-kit-checkout` adds to that one
command the pushed-ref check (`platform/FR-272`), the link replacement and
the `lagrange_source/1` form (`platform/FR-271`); a second command would
lack all three.

For 2.1: under `platform/FR-271` the root pin reads
`{:lagrange, lagrange_source(git: URL, ref: REF)}`, and with
`LAGRANGE_PATH` set the resolved dependency is a `path:` one. A step that
reads the resolved dependency (`Mix.Project.config()[:deps]` or
`mix.lock`) refuses every lane on a local kit checkout; it must read the
ref from the source text.

## Fault layer

Plan

The task list names a command and a reading that the platform's pin
command and the new pin form contradict; the owner's goal (a product
moves to a verified tag in one revertible commit) is unchanged.

## Proposed replacement

> 2.1 Add a precommit step for products that fails when the `ref:` of the
> root `mix.exs` Lagrange entry, read from the source and inside
> `lagrange_source/1` when present, is not a `stable-*` tag, naming the
> newest tag. Verify: fixture `mix.exs` files with `branch: "main"`, with a
> tag, and with `lagrange_source(git: URL, ref: TAG)` under
> `LAGRANGE_PATH` set; the first fails, the other two pass.

> 2.2 Move a product to a tag by `mix lagrange.upgrade TAG`, in one commit
> holding the pin, the lock and the upgraders' edits between the two tags.
> Verify: a fixture product's move between two tags with no upgrader
> touches only `mix.exs` and `mix.lock`, and a revert of the commit
> restores the old tag's lock.

and in the proposal: "Moving to a newer tag is one commit made by `mix
lagrange.upgrade TAG`, so a revert returns the product to the old tag."

## Behavior change?

**YES**

A move to a tag that carries an upgrader also commits the upgrader's
edits, and no `mix lagrange.pin.move` task exists. A person decides.

## Blast radius

coupled
Capabilities affected: testing, platform

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [x] tasks.md (regenerate, do not hand-patch)
- [ ] tests for <criterion ids>

## Alternatives considered

- Keep `mix lagrange.pin.move` as a thin alias of `mix lagrange.upgrade`
  that refuses a non-tag ref. Rejected for now: one more name for the
  same act; the tag check belongs in the precommit step 2.1 adds.
- Keep pin-and-lock-only and run the upgraders in a second commit.
  Rejected: the first commit leaves a product that may not compile, and a
  revert of only one of the two commits leaves it half-moved.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: accept as recommended. Task 2.2 moves a product by `mix lagrange.upgrade TAG`, so the upgraders and the pushed-ref check of let-a-product-lane-use-its-own-kit-checkout run; task 2.1 reads the ref from the root `mix.exs` source, inside `lagrange_source/1` when present.
