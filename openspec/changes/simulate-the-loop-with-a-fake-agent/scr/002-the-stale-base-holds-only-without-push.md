# SCR-002: design D4's stale local base cannot last in a world that pushes

Status: accepted

Recommended: accept; S1's world runs without `push: true`, as the storm's host did, and the world's topology check skips the loop clone's own `main` when the world does not push.

<!-- Written by lane simfix-1125 while building task 3.1. -->

## Trigger

Signature: contradiction
Criterion: design D4 of this change; task 3.1; `coding-loop/FR-307/S1`
Iterations affected: 1 (lane/simfix-1125, task 3.1)
Cost to date on this criterion: $0.00

## Current text

> The world's loop clone gets a local `main` held one commit behind the mirror's `green`, with that commit adding generated files. This is the host's state on the day of the storm.

## Why the loop cannot satisfy it

The topology world of `testing/FR-1189` runs the loop with `loop: [push: true]`. Under it every watch tick calls `Lagrange.Loop.Land.follow/3` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:83`), which fetches `origin` and moves the local `main` onto the mirror's (`packages/lagrange_loop/lib/lagrange/loop/land.ex:160`). MEASURED 2026-11-25 on lane simfix-1125: with the stale base built before tick 1 and `push: true`, the fault of task 3.1 (`Git.fork_point/2` returning `"main"`) was not caught; S1 passed, because the local `main` already equalled the mirror's when the plan run began. The stale base of the storm only lasts on a loop that does not push, where a landing goes to the clone's local `main` by design (`coding-loop/FR-933/S2` of the draft `push-a-plan-landing-to-the-mirror`), which the topology check "no clone holds a local commit on main" then reports.

## Proposed text

> The world's loop clone gets a local `main` held one commit behind the mirror's `green`, with that commit adding generated files, and the world runs without `push: true`, as the host did on the day of the storm. In a world that does not push, the topology check "no clone holds a local commit on main" skips the loop clone's own `main`, where its landings go.

## Interim

Built as the proposed text: `World.new/3` takes `push:` (default `true`), S1 sets `push: false`, and the check skips `refs/clone/loop/main` only then. With it the fault of task 3.1 is caught: the plan never converges.

## Decision

By: person
Date: 2026-11-25
Rationale: accept as recommended; the lane built the proposed text and its fault is caught.
