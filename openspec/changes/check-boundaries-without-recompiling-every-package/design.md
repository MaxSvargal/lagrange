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

### D2. A missing or foreign manifest forces

A package with no `compile.boundary_references`, or one written by a
different Boundary version, is compiled with `--force`, as today.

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
