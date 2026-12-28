# SCR-001: a build of the same commit made in another directory is not new code

Status: accepted

Recommended: accept: `coding-loop/FR-310` leaves out object files compiled from the running commit in another directory; behaviour YES.

Covers: openspec/changes/restart-the-watch-on-new-code/specs/coding-loop/spec.md

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-310`

## Current text

> the code has changed when the lock digest differs or any of those loaded modules reads `modified` by `:code.module_status/1`.

## Why the loop cannot satisfy it

`Lagrange.Loop.NextBuild` compiles a product's next build in `.git/next` and swaps it in. Two builds of one Lagrange commit differ in two modules by the directory written into them: `Lagrange.Loop.Build` and `Lagrange.Loop.Store` (Spark keeps the source path of each declaration). So each landing in a product restarted the watch with an unchanged pin, against the requirement's own sentence that a watch whose code has not changed does not exit.

MEASURED 2026-12-28 on the RESHER watch: restarts at 20:42, 21:15 and 21:39 with the pin at 07ecaa046b, after the landings of 20:17, 21:02 and 21:26. Each cost over one hour of CPU, 7 to 8 GB at the peak and about ten minutes without a start.

## Fault layer

Spec

## Proposed replacement

> A module whose object file was compiled from the running Lagrange commit in another directory is not changed: a product's landing swaps in such a build, and only the source path in it differs.

## Behavior change?

**YES**

The watch goes on after a landing that moves no pin. A new pin, a new lock, an edit in place and a build of unknown commit restart it as before.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/
- [ ] tasks.md
- [ ] design.md
- [x] tests: `packages/lagrange_loop/test/lagrange/loop/code_identity_test.exs`

## Decision

By: the orchestrator, item 12 of the owner's standing permissions
Date: 2026-12-28
Rationale: the requirement already forbids an exit of a watch whose code has not changed; the text named the wrong measure of it.
