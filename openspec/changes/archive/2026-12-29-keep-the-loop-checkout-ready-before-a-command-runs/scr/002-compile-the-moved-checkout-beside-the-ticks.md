# SCR-002: A compile before the deliveries holds them for its whole length

Status: accepted

Recommended: a) the one compile runs beside the ticks and the deliveries start at once.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-742`
Iterations affected: RESHER watch on host 178, 2026-12-24
Cost to date on this criterion: 20 min and more with no brief, answer or start while a child `mix` of the watch compiled

## Current text

> the watch SHALL compile the checkout once under its build lock before it starts
> deliveries, and record the commit it built.

> A compile that fails SHALL be named in `status` and the deliveries SHALL start
> as now, each compiling for itself.

S1: "it compiles once, then starts both deliveries".

## Why the loop cannot satisfy it

A compile inside the tick is the standstill the work is to remove. A delivery does
not need the new build: the loop commands run Lagrange, not the product, and the
build there is serves them.

## Fault layer

Spec

## Proposed replacement

a) - "the watch SHALL compile the checkout once beside its ticks, as
     `coding-loop/FR-741` prepares a moved lock, record the commit it built and
     swap the build in without a restart. Deliveries SHALL start meanwhile on the
     build there is, with `--no-deps-check`."
   - "A compile that fails SHALL keep the `deps:<checkout>` item, named in
     `status`, and the deliveries SHALL start on the build there is. A tree the
     compiler refused SHALL not be compiled again; any other failure SHALL be
     tried again."
   - S1: "it compiles once beside its ticks, and both deliveries start in the
     first tick, neither compiling nor waiting on the build lock".
b) Leave the text and accept the wait before the deliveries.

## Behavior change?

**YES**

Deliveries of a just moved checkout start before its build is current.

## Blast radius

contained
Capabilities affected: loop-watch

## Downstream regeneration required

- [ ] specs/loop-watch/spec.md

## Alternatives considered

Holding only the deliveries, not the tick, until the compile ends keeps answers
waiting for minutes with nothing gained.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained Lagrange SCRs)
Date: 2026-12-24
Rationale: Option a. A delivery on the build at hand starts at once; a failed compile stays visible as one item.
