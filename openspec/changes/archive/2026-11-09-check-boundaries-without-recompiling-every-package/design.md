## Context

Profiling the gates for the Rust question
(`scan-the-repository-once-per-gate-run` holds the whole table) put
`boundary.packages` at 199.9 s of a 203 s `mix precommit --all`. Its
cost is one forced compile per package; Rust has nothing to take here.

## Decisions

### D1. Read what the Boundary compiler already stored

Task 1.1 first checks the premise on the fixture: after one compile, a
second, non-forced `mix compile` prints the Boundary warning again. If
it does, the step drops `--force`. If it does not, the step keeps a
content hash of each package's sources and its path dependencies'
sources, and forces only the packages whose hash differs from the last
clean pass; the scenarios hold either way.

Premise checked on the fixture with Boundary 0.12.0: a second,
non-forced `mix compile` prints the warning again, read from
`compile.boundary_references` while no module recompiles. The step
takes the first branch and drops `--force`.

### D2. A missing or foreign manifest forces

A package with no `compile.boundary_references`, or one written by a
different Boundary version, is compiled with `--force`, as today.

This is load-bearing, not a precaution: with the references manifest
removed and the build otherwise current, a non-forced compile reports
nothing. The stored version is the `version` field of
`compile.boundary_view_v2`; the running one is the `:boundary`
application's `vsn`. A package's build is
`_build/test/lib/<directory name>`.

### D3. What the step's compile and report change

- The compile passes `--no-protocol-consolidation`: the step reads
  warnings and runs no code, so consolidating each package's protocols
  is work it does not use.
- A Boundary warning is reported with its continuation lines (the
  reason and the `file:line`), without the documentation link, so a
  report read from the manifest names the call the way a forced
  compile does.

## Reuse record

- `Gatehouse.Tests.Lanes.side_by_side/3` and `boundary_failures/1`:
  reused.
- `Ops.Lanes.seed_builds/2`: reused.

## Enforcement

`testing/FR-1054/S1` and `S2` in `ops/test/boundary_packages_test.exs`.

## Risks / Trade-offs

- **A warning Boundary prints only while compiling a module** would be
  missed by D1's first branch; task 1.1's premise check and S1 catch it
  and select the second branch.

## Open Questions

None.

## Measurements

`mix gatehouse.step boundary.packages --format json` on the whole tree
with a current build, three runs each, MEASURED 2026-11-06 on 14 cores.
Before ran in a detached worktree at the commit before this change,
with the build, deps and package builds cloned from this one; after ran
here. Both printed `{"status":"passed","step":"boundary.packages","findings":[]}`,
byte for byte the same. `/usr/bin/time` does not see the package
compiles' CPU, so only wall is recorded.

| Run | Before (forced), wall | 1-minute load | After, wall | 1-minute load |
|---|---|---|---|---|
| 1 | 235.40 s | 53.7 | 69.00 s | 55.2 |
| 2 | 232.93 s | 58.6 | 75.36 s | 53.7 |
| 3 | 243.30 s | 55.0 | 72.65 s | 53.0 |
| median | 235.40 s | | 72.65 s | |

The machine never fell under a load of 10 while other lanes ran, so
the 30 s target is not judged here: at the same load the step takes
31% of its forced time. In a `mix precommit` run on this tree at a load
near 14 the step took 7.0 s (MEASURED 2026-11-05).
