# SCR-003: coding-loop/FR-509/S2 expects a loop command to compile a stale product

Status: accepted

Recommended: accept; a `mix lagrange.loop` command never compiles the project it runs in, only the dependencies Mix compiles to find the task, so S2 becomes "neither compiles the product, both exit 0".

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-509/S2`
Iterations affected: 0 (found on dev1, 2026-11-21, while fixing the build lock on `lane/loop-build-lock`)
Cost to date on this criterion: $0.00

## Current text

> #### Scenario: a stale build {#coding-loop/FR-509/S2}
> - **GIVEN** the fixture checkout with one source file touched
> - **WHEN** `status` and `inbox` start at once
> - **THEN** one compiles, the other waits and then runs, and both exit 0

## Why the loop should not satisfy it

MEASURED 2026-11-21 on dev1 (`journalctl --user -u lagrange-loop-8ddb3f13`
and `-20019fd4`, load 30 to 35 on 16 cores): the watch started four RESHER
runs at 19:04 MSK in `/home/dev1/loops/resher`, whose checkout had moved at
18:10. Each `mix lagrange.loop run` ran `app.config`, which compiles the
project; the first compiled all of RESHER under the checkout's one build
lock ("Generated resher app" at 19:13:06), and the other runs, two
`decide` commands and the watch's own commands printed "Waiting for lock on
the build directory" twelve times over nine minutes, each behind another
holder. The loop's code is in the Lagrange dependencies, which Mix's
`deps.loadpaths` compiles before it finds the task; nothing in the loop
needs the product's own modules (the loop's settings name no product
module). A stale product is the common case on a loop host, since every
landing moves the checkout.

## Fault layer

Spec

S2 states a compile the loop never needs; the outcome a person feels
(every command finishes, none waits minutes on a product compile) is the
requirement's own first sentence.

## Proposed replacement

> #### Scenario: a stale build {#coding-loop/FR-509/S2}
> - **GIVEN** the fixture checkout with one source file touched
> - **WHEN** `status` and `inbox` start at once
> - **THEN** neither compiles the project's sources, and both exit 0

and one sentence in the requirement:

> A `mix lagrange.loop` command SHALL NOT compile the project it runs in.

## Behavior change?

**YES**

A loop command loads the product's last build as it is and does not use
its consolidated protocols, which may predate the dependencies just
compiled.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] specs/coding-loop/spec.md (`coding-loop/FR-509` and S2)
- [ ] contract.yaml (person): the row `coding-loop/FR-509/S2` keeps its id
- [ ] tests for `coding-loop/FR-509/S2` (`cli_build_lock_test.exs`, "a loop command does not compile the product's sources")

## Alternatives considered

- A build path per run (`MIX_BUILD_PATH`). Rejected: each run would then
  compile the whole product once more, the CPU a loaded host lacks.
- Compile only when the build is current. Rejected: a current build
  compiles nothing anyway; the wait that costs minutes is the stale one.

## Decision

By: person (owner, standing item 13)
Date: 2026-11-21
Rationale: accepted as proposed; the loop needs no product module, and a compile of the product under the one build lock stood every other loop command for nine minutes on dev1.
