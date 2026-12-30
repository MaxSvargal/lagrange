# SCR-002: the queue lands in order and does nothing else

Status: accepted

Recommended: accept; keep the queue and its one lander, which work, and withdraw the parts that later rules replaced.

## Trigger

Signature: approved text that contradicts living requirements
Criterion: `coding-loop/FR-155/S4`, `coding-loop/FR-157`, `coding-loop/FR-535`, `coding-loop/FR-536`, `coding-loop/FR-537`, `coding-loop/FR-249`, `coding-loop/FR-251`
Iterations affected: 0
Cost to date on this criterion: not measured

## Current text

specs/coding-loop/spec.md, `coding-loop/FR-155`:

> an entry whose step fails SHALL leave the queue as returned, with
> the step and its first finding written to the lane's report

`coding-loop/FR-536`:

> Before it merges a branch, the lander SHALL ask the authorship predicate
> (`verification/FR-1310`) about each path the `readonly:` setting protects

## Why the loop cannot satisfy it

- `coding-loop/FR-10394` is living and says the opposite of
  `coding-loop/FR-155/S4`: a failed entry stays queued and is skipped until
  its head changes. Two tests guard it.
- `coding-loop/FR-157` archives a change in the lander. The loop archives a
  change that arrives finished (`coding-loop/FR-269`).
- `coding-loop/FR-535` moves `mix lagrange.land` into a package. A product
  lands with `mix gatehouse.hotfix.land` (`landing/FR-008`), and the steward
  uses the command its repository has.
- `coding-loop/FR-536` needs a predicate that no landed change defines yet.
  `landing/FR-010` runs the commit hook's guards over the range that
  `mix gatehouse.hotfix.land` pushes.
- `coding-loop/FR-249` and `coding-loop/FR-251` change text only for the
  move of `coding-loop/FR-535`.

## Fault layer

Spec

## Proposed replacement

`coding-loop/FR-155`: the sentence quoted above becomes

> an entry whose step fails SHALL be logged with the step and its finding
> and handled by `coding-loop/FR-10394`

Its scenario S4 is withdrawn. `coding-loop/FR-157`, `coding-loop/FR-535`,
`coding-loop/FR-536` and `coding-loop/FR-537` are withdrawn, and
`coding-loop/FR-249` and `coding-loop/FR-251` keep their living text.

## Behavior change?

**YES**

Nothing that works today changes. The withdrawn parts were never built.

Two gaps stay open and go to a new draft: `mix lagrange.ship` runs no guard
over who wrote a protected file, and the shipped skills tell a product to
run a command that only this repository has.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md
- [x] proposal.md and design.md
- [x] tasks.md (1.2, 2.1, 2.2, 3.1 and 5.1 to 5.5 go)
- [x] contract.yaml, a person's commit

Covers: contract.yaml#coding-loop/FR-155/S4
Covers: contract.yaml#coding-loop/FR-157/S1
Covers: contract.yaml#coding-loop/FR-157/S2
Covers: contract.yaml#coding-loop/FR-157/S3
Covers: contract.yaml#coding-loop/FR-157/S4
Covers: contract.yaml#coding-loop/FR-157/S5
Covers: contract.yaml#coding-loop/FR-535/S1
Covers: contract.yaml#coding-loop/FR-535/S2
Covers: contract.yaml#coding-loop/FR-535/S3
Covers: contract.yaml#coding-loop/FR-536/S1
Covers: contract.yaml#coding-loop/FR-536/S2
Covers: contract.yaml#coding-loop/FR-536/S3
Covers: contract.yaml#coding-loop/FR-536/S4
Covers: contract.yaml#coding-loop/FR-537/S1
Covers: contract.yaml#coding-loop/FR-537/S2
Covers: contract.yaml#coding-loop/FR-537/S3
Covers: contract.yaml#coding-loop/FR-249/S1
Covers: contract.yaml#coding-loop/FR-249/S2
Covers: contract.yaml#coding-loop/FR-249/S3
Covers: contract.yaml#coding-loop/FR-249/S4
Covers: contract.yaml#coding-loop/FR-249/S5
Covers: contract.yaml#coding-loop/FR-251/S1
Covers: contract.yaml#coding-loop/FR-251/S2
Covers: contract.yaml#coding-loop/FR-251/S3
Covers: contract.yaml#coding-loop/FR-251/S4

## Alternatives considered

- Build the rest as written: rejected. It would replace living rules with
  older ones.
- Withdraw the whole change: rejected. The queue works, and living text and
  open changes rest on `coding-loop/FR-155`.

## Risk

Open changes that cite the withdrawn ids have to name what replaced them.

## Decision

By: the owner, in chat
Date: 2026-12-30
Rationale: the owner answered yes to cutting this change down to the working queue and archiving it, with a new draft for the two gaps.
