# SCR-001: The deps fetch of a moved lock stops the watch for its whole length

Status: accepted

Recommended: a) the watch prepares the moved checkout beside itself and switches once it is built.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-741`
Iterations affected: RESHER watch on host 178, 2026-12-24, 5 pin moves
Cost to date on this criterion: 25 to 47 min with no watch event after each move, about 2 to 3 h that day

## Current text

> At each tick, before it starts a loop or a delivery, the watch SHALL compare
> the sha256 of the checkout's `mix.lock` with the stamp `deps/.lagrange-lock`

> On a difference or no stamp, whatever moved the checkout, it SHALL run `mix
> deps.get` once under the checkout's build lock and write the stamp.

> When the fetched lock pins other Lagrange code than the watch runs, the watch
> SHALL then exit 75

> the commands the watch starts SHALL run with `--no-deps-check` until a fetch
> succeeds, when the item closes.

S1: "it runs the deps fetch once before any start". S3: "the watch exits 75 before
it starts anything".

## Why the loop cannot satisfy it

A fetch before any start holds the tick for the fetch, and the restart then
compiles the new pin before its first tick. Nothing is started, delivered or
landed meanwhile. The owner's invariant for this work is that a move to a new pin
never stops the loop.

## Fault layer

Spec

## Proposed replacement

a) - "On a difference, whatever moved the checkout, a process of the watch SHALL
     run `mix deps.get` and `mix compile` for the wanted commit in a worktree in
     the checkout's git directory, while the watch goes on ticking, starting and
     delivering on the build it runs. A newer wanted commit with another
     `mix.lock` SHALL replace the preparation under way. Once the build is made
     the watch SHALL swap `deps/` and `_build/` in by rename, with the stamps
     `deps/.lagrange-lock` and `_build/.lagrange-commit`."
   - "A checkout with no build stamp SHALL be compiled where it is by the watch's
     first tick, which writes both stamps; one whose deps fail Mix's check SHALL
     be prepared as a difference."
   - "After the swap of a lock or a pin other than the running one the watch
     SHALL exit 75."
   - "While the checkout's deps or build are stamped for another lock or commit
     than it holds, the commands the watch starts SHALL run with
     `--no-deps-check`."
   - "A preparation that fails SHALL leave the checkout, its deps and its build
     as they were and keep one `deps:<checkout>` item with the end of its output."
   - S1: "it fetches once beside its ticks, swaps the build in with the stamp of
     the new lock and exits 75, and the next watch fetches nothing".
   - S3: "ticks, starts and deliveries go on at the old commit during the fetch, a
     second pin that lands meanwhile is the only one prepared, and the watch exits
     75 once, on the built commit".
b) Leave the text and accept the standstill of each move.

## Behavior change?

**YES**

The watch starts work on the old commit while the next build is made. For that
time the base stays at the old commit in the watch's checkout.

## Blast radius

contained
Capabilities affected: loop-watch

## Downstream regeneration required

- [ ] specs/loop-watch/spec.md

## Alternatives considered

A second checkout per host that the unit file switches to would need a role change
and a second path in every drop-in. The build lock is not taken: the preparation
works in a tree no command uses, and the swap is two renames.

Limit of a): on a runtime copy (`coding-loop/FR-10244`) a moved lock with the same
Lagrange pin still updates the running copy's build inside the switching tick.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained Lagrange SCRs)
Date: 2026-12-24
Rationale: Option a. The loop stood still for 25 to 47 minutes at each move of the platform version; ticks on the old commit meanwhile lose nothing, because the base moves only with its build ready.
