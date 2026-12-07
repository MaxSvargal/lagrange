# SCR-002: task 2.1 refuses a pin to a `green` commit that `raise-a-consumers-pin-after-a-green-platform-main` raises to

Status: accepted

Recommended: accept; task 2.1 accepts, beside a `stable-*` tag, a pin to a commit that is `green`, or an ancestor of `green`, on the platform's mirror, and refuses any other ref on a product's `main`.

<!-- Written by the orchestrator answering Open Question 1 of raise-a-consumers-pin-after-a-green-platform-main (its task 4.2). -->

## Trigger

Signature: contradiction
Criterion: `pin-products-to-a-stable-release-tag` task 2.1, against `raise-a-consumers-pin-after-a-green-platform-main` (Open Question 1, option (a))
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> 2.1 Add a precommit step for products that fails when the `ref:` of the
> root `mix.exs` Lagrange entry, read from the source and inside
> `lagrange_source/1` when present, is not a `stable-*` tag, naming the
> newest tag.

and the proposal: "A product's Lagrange dependency pins one such tag, never
`main`" and "A product loop's checkout resolves Lagrange only to a
`stable-*` tag".

## Why the loop cannot satisfy it

`raise-a-consumers-pin-after-a-green-platform-main` raises a consumer's pin
to the platform's `green` commit after a whole prepush passed on that exact
tree. Task 2.1 as written makes the consumer's own precommit refuse that
raise, so the two approved changes cannot both land.

## Fault layer

Plan

## Proposed replacement

> 2.1 Add a precommit step for products that fails when the `ref:` of the
> root `mix.exs` Lagrange entry, read from the source and inside
> `lagrange_source/1` when present, is neither a `stable-*` tag nor a
> commit that is `green`, or an ancestor of `green`, on the platform's
> mirror, naming the newest tag and the `green` commit. Verify: fixture
> `mix.exs` files with `branch: "main"`, with a tag, with a commit that is
> an ancestor of a fixture `green` ref, with a commit that is not, and with
> `lagrange_source(git: URL, ref: TAG)` under `LAGRANGE_PATH` set; the
> first and fourth fail, the others pass.

and the proposal's two sentences gain "or a commit proved `green`" (patch
`lgasks-1203-pin-products-to-a-stable-release-tag.patch`).

## Behavior change?

**YES**

A product's `main` may pin a proved `green` commit as well as a tag; a pin
to a branch or an unproved commit is still refused.

## Blast radius

coupled
Capabilities affected: none (`skip_specs: true`); tasks.md and proposal.md of this change

## Downstream regeneration required

- [x] tasks.md 2.1 (the text above)
- [ ] proposal.md (the patch above, a person commit)

## Alternatives considered

- (b) Raise to the newest `stable-*` tag at or below `green`, cutting a tag
  at each `green`. Rejected: a tag per green commit adds a ritual with no
  proof the `green` ref does not already carry.
- (c) Keep tags only. Rejected: products see platform fixes only at the
  next tag, which is the delay the raise change removes.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted; task 2.1 accepts a tag or a commit at or below `green` on the platform's mirror. Reason: `green` is the proof a tag asks for (a prepush on the exact tree), so products get platform fixes without waiting for a tag and an unproved pin is still refused.
