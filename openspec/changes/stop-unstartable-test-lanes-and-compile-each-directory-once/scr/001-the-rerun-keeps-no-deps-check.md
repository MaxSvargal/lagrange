# SCR-001: the held-back rerun must keep `--no-deps-check`

Status: accepted

Recommended: accept; design D4 says the rerun passes `compile_lanes: :built`, not `compile_lanes: false`, so its lanes still run with `--no-deps-check`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: design D4 against `testing/FR-1229` (compile each lane directory once, lanes run `--no-deps-check`)
Iterations affected: 0 (found implementing task 2.1, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

> **D4. The rerun skips compiles with the option it already has.**
> `run/3` passes `compile_lanes: false` next to `compile: false` in the
> held-back rerun. Lanes then run without `--no-deps-check`, as the
> existing option decides.

## Why the loop cannot satisfy it

`compile_lanes: false` drops `--no-deps-check` from the lane command
(`packages/gatehouse/lib/gatehouse/tests/lanes.ex`, `no_compile`). Without
the flag, lanes of the rerun run their own deps check and compile in
parallel in one build directory, which is the build race `testing/FR-1229`
exists to prevent. The built code therefore uses a third value,
`compile_lanes: :built`: skip the up-front compile, keep the flag.
`testing/FR-1329` already says so; only D4 disagrees.

## Fault layer

Design

The requirement and the tasks are right; one design sentence names the
wrong option value.

## Proposed replacement

> **D4. The rerun skips compiles with `compile_lanes: :built`.**
> `run/3` passes `compile_lanes: :built` next to `compile: false` in the
> held-back rerun. The lane directories were compiled by the first pass
> on this tree, so the rerun compiles nothing up front, and its lanes keep
> `--no-deps-check` so they cannot race on the build directory
> (`testing/FR-1229`). *Check:* the rerun is on the same tree, seconds
> later, in the same run, so the build is fresh.

## Behavior change?

**NO**

The code and the specs already do this; the text of the design is
corrected to match.

## Blast radius

local
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (none)
- [ ] specs/testing/spec.md (none, `testing/FR-1329` already says `:built`)
- [ ] tasks.md (none)
- [ ] tests (none, `lanes_rerun_compile_test.exs` already covers it)

## Alternatives considered

- Build `compile_lanes: false` as written. Rejected: it reopens the
  `testing/FR-1229` build race in the rerun.
- Leave D4 and let the code differ. Rejected: a reader of the design
  would change the option back.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as recommended; design D4 names `compile_lanes: :built`, so the held-back rerun skips the up-front compile and keeps `--no-deps-check` (`testing/FR-1229`).
