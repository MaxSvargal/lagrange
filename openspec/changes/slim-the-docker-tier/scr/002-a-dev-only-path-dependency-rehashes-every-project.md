# SCR-002: a change to a dev and test path dependency rehashes every project

Status: accepted

Recommended: accept; key `sobelow` on the project's own files only, and let a path dependency declared `only: [:dev, :test], runtime: false` enter the other static hashes only through the files the project evaluates from it.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: repeat-gap
Criterion: `testing/FR-1125` (reused by `testing/FR-1289` and `testing/FR-1290` of `spend-the-prepush-on-what-changed`, and by `testing/FR-1306` of `bound-the-prepush-plan-and-stop-it-at-the-first-red`)
Iterations affected: 0 (found reading prepush b0216ad8 on dev1, 2026-11-16, before 12.1 is built)
Cost to date on this criterion: $0.00

## Current text

> `boundary.packages` and `sobelow` SHALL record a project as passed in
> the pass store under a hash of the project's files outside `test/`,
> `deps/` and `_build/`, the lock, the files of the path dependencies the
> project compiles against, the step's configuration and the tool's
> version, and SHALL skip, printing it as passed on that hash, a project
> whose hash has a recorded pass.

## Why the loop cannot satisfy it

The text can be built, but it will not deliver the skip it exists for.
`gatehouse` is a path dependency of 25 of the 26 projects, declared for
dev and test with `runtime: false`, so "the files of the path
dependencies the project compiles against" puts all of gatehouse in 25
hashes. The packages most often changed in the speed work are gatehouse
and its friends, so a gatehouse diff reruns `boundary.packages` and
`sobelow` on 25 projects, and `testing/FR-1289` (compile alone) and
`testing/FR-1290` inherit the same hash. In b0216ad8 those steps took
1,274 s (`boundary.packages`), 1,101 s (`sobelow`) and 296 s (compile
alone). The speed-chain amendment already estimates a near-zero saving
from this skip for a gatehouse diff.

Two facts make the wide hash wider than the tools need:

- Sobelow scans the project's own source, never its dependencies, so no
  dependency file can change its findings.
- A dev and test, `runtime: false` dependency is not compiled into the
  project's `lib`; it reaches `boundary.packages` and compile alone only
  through the files `mix.exs` evaluates from it (for example
  `deps/gatehouse/priv/mix/gate_slot.exs`) and through modules of it that
  the project's `lib` names, which a `runtime: false` dependency should
  not have.

## Fault layer

Spec

The rule names the inputs; the inputs it names are wider than what the
two tools read.

## Proposed replacement

> `boundary.packages` and `sobelow` SHALL record a project as passed in
> the pass store under a hash of its inputs, and SHALL skip, printing it
> as passed on that hash, a project whose hash has a recorded pass. For
> `sobelow` the inputs SHALL be the project's files outside `test/`,
> `deps/` and `_build/`, the step's configuration and the tool's version.
> For `boundary.packages` they SHALL be those, the lock, and the files of
> each path dependency the project compiles against at runtime; a path
> dependency declared `only: [:dev, :test]` with `runtime: false` SHALL
> enter only through the files the project's `mix.exs` evaluates from it
> and the files of its modules the project's `lib` names. A project with
> an input that cannot be hashed, or whose dependency declarations cannot
> be read, SHALL be run.

New scenarios:

- **a dev-only dependency changed**: GIVEN two fixture packages recorded
  passing both steps, where the second declares the first `only: [:dev,
  :test], runtime: false` and its `mix.exs` evaluates one file of it;
  WHEN a `lib` module of the first changes; THEN both steps run the first
  package and print the second as passed. WHEN instead the evaluated file
  changes; THEN `boundary.packages` runs both and `sobelow` runs only the
  first.
- **sobelow ignores dependencies**: GIVEN S2's runtime path dependency;
  WHEN a module of the first changes; THEN `sobelow` runs the first only,
  and `boundary.packages` runs both, as in S2.

`testing/FR-1289` and `testing/FR-1290` keep "the project hash of
`testing/FR-1125`", which then means the `boundary.packages` inputs.

## Behavior change?

**YES**

Fewer projects run on a dependency diff. A finding that a dev-only
dependency change could cause in a project that does not evaluate the
changed file, or a `runtime: false` dependency whose modules `lib` names
indirectly (through a macro expansion the hash does not see), would be
missed until `mix prepush --all` or the next change to that project.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (`proposed/contract.yaml`, two scenarios added under `testing/FR-1125`)
- [x] specs/testing/spec.md (`testing/FR-1125` body and scenarios)
- [x] tasks.md (task 12.1, or task 2.0 of `spend-the-prepush-on-what-changed` once the amendment moves it)
- [ ] tests for `testing/FR-1125/S1` to `S5`

ESTIMATE, not measured: on a gatehouse-only diff, `sobelow` scans 1
project instead of 25 and `boundary.packages` the projects that evaluate
the changed gatehouse files (for a `lib` change, gatehouse alone), about
2,000 of the 2,375 s those two steps took in b0216ad8; compile alone
saves in proportion under `testing/FR-1289`.

## Alternatives considered

- Drop path dependencies from every hash and rely on `mix prepush --all`
  nightly. Rejected: a runtime path dependency does change what
  `boundary.packages` sees, which S2 guards.
- Hash by the modules a project's code reaches (the node closure of
  `select-tests-by-the-functions-they-reach`). Rejected for now: it needs
  that change's graph on the static steps, and the declaration rule gets
  most of the saving with what `mix.exs` already says; it can follow.
- Leave the text and narrow nothing. Rejected: the amendment and the
  b0216ad8 numbers show the skip would rarely fire on the diffs that
  dominate the speed work.

## Decision

By: person (owner)
Date: 2026-11-16
Rationale: accepted as recommended; sobelow is keyed on the project's own files only, and a runtime: false dev and test path dependency enters the boundary.packages hash only through the files mix.exs evaluates from it.
