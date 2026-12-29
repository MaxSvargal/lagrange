# SCR-001: recorded runs find missing links and choose no test

Status: accepted

Recommended: accept; keep the recorder, and withdraw the selection by coverage in favour of the one graph of `build-one-dependency-graph-from-the-compiler`.

## Trigger

Signature: two selections of the same tests from two sources
Criterion: `testing/FR-1382`, `testing/FR-1383` and `testing/FR-1384`, against `testing/FR-12206`
Iterations affected: 0
Cost to date on this criterion: code for `testing/FR-1381` to `testing/FR-1384` stands on the branch `lane/locseltests-1202` and has not landed

## Current text

specs/testing/spec.md, `testing/FR-1381`:

> The merged map SHALL also hold each repository code file's direct
> compile-time dependencies, the modules each code file defines, the commit
> the run checked out and a format version

`testing/FR-1382`:

> `mix gatehouse.affected --since-base --by coverage` SHALL select, from the
> diff between the fork (`testing/FR-1374`) and the working tree, every test
> file whose recorded modules or whose app's load set hold a recompiled
> module

## Why the loop cannot satisfy it

It can. The text would leave two selections beside each other, each with its
own misses. A recorded run shows what a test did once. A test that takes
another branch after a change runs a module the map does not hold, and the
selection leaves the test out.

A map from a shared run also gives a test file what another file ran.
MEASURED 2026-12-29 in gatehouse: a shared run showed 168 calls outside the
compiler graph in 80 test files. With each file run alone there were none.

The compile edges and the modules per file are in the compiler records of
`testing/FR-12202`, so the map would hold a second copy.

## Fault layer

Spec

## Proposed replacement

`testing/FR-1381`: the sentence quoted above becomes

> The merged map SHALL also hold the commit the run checked out and a format
> version

`testing/FR-1382`, `testing/FR-1383` and `testing/FR-1384` are withdrawn.
`testing/FR-12206` takes their place: the map names missing links, each one is
confirmed by a run of the file alone, and a confirmed link only adds tests.
`testing/FR-004` already reports a failure that a selection missed.

`deployment/FR-430` stays as it is.

## Behavior change?

**YES**

`--by coverage` is not built. Nobody uses it today. RESHER's change 215 waits
for it: its task 2.1 names tasks 2.3 and 4.2 of this change, and has to name
the graph's selection or its own `hub:` cap instead.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (the sentence of FR-1381; FR-1382 to FR-1384 go)
- [x] proposal.md (What Changes, Metric) and design.md (D3 to D6)
- [x] tasks.md (1.4 loses the compile edges; 2.1 to 3.2, 5.1 and 5.2 go; 5.3
  keeps the map ref and the closing checks)
- [x] contract.yaml, a person's commit
- [ ] RESHER change 215, task 2.1 (in that repository)

Covers: contract.yaml#testing/FR-1382/S1
Covers: contract.yaml#testing/FR-1382/S2
Covers: contract.yaml#testing/FR-1382/S3
Covers: contract.yaml#testing/FR-1382/S4
Covers: contract.yaml#testing/FR-1382/S5
Covers: contract.yaml#testing/FR-1383/S1
Covers: contract.yaml#testing/FR-1383/S2
Covers: contract.yaml#testing/FR-1383/S3
Covers: contract.yaml#testing/FR-1383/S4
Covers: contract.yaml#testing/FR-1384/S1
Covers: contract.yaml#testing/FR-1384/S2

## Alternatives considered

- Keep both selections: possible, and `build-one-dependency-graph-from-the-compiler`
  works either way. It leaves two answers to one question and two miss rates.
- Use the map to narrow the graph's selection: rejected. It removes a test
  because of what a past run did not do.
- Withdraw the recorder too: rejected. It is the only source that finds a link
  nobody declared.

## Risk

The selection by coverage may be smaller than the graph's. That was not
measured. If the graph stays too wide in a package, this decision can be
opened again with both figures.

## Decision

By: the owner, in chat
Date: 2026-12-29
Rationale: approved with the dependency graph change; one graph chooses the tests, and the recorded runs find what it lacks.
