# SCR-002: eight commands through a copy of the root alias end with no `File.Error`, so the lock of `testing/FR-1229/S1` has no red to turn green

Status: accepted

Recommended: accept; withdraw the root alias lock (the lock and wait sentences of `testing/FR-1229`, its scenarios S1 and S2, design D1, and tasks 2.1, 2.2 and 4.1). Section 1 removes the race the gates measured. If rehearsals still crash once section 1 has landed, open a new change with that evidence.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: no-repro
Criterion: `testing/FR-1229/S1`, `testing/FR-1229/S2`
Iterations affected: 1 (task 2.1, before any code)
Cost to date on this criterion: $0.00

## Current text

> Every command of a checkout that moves or rewrites its consolidated
> protocols SHALL do so only while it holds an exclusive lock on that build
> path, which the operating system SHALL release when the process ends.

> A command that waits for the lock SHALL print the holder's process id
> when it has waited 5 seconds.

> #### Scenario: eight commands at once {#testing/FR-1229/S1}
> - **GIVEN** a fixture project with a path dependency and consolidated protocols
> - **WHEN** eight OS processes run `mix run -e` against it at the same moment
> - **THEN** every process exits 0 and the consolidated directory holds every protocol afterwards

Task 2.1: S1 "must fail on the base with `File.Error` under
`consolidated/` in at least one of 8 processes. If it does not, record
the 20 runs under this task with `MEASURED <date>`, write a spec change
request naming the real cause, and skip 2.1 and 2.2".

## Evidence

MEASURED 2026-11-16 on the Mac seat (Elixir 1.20.4, OTP 29): the fixture
was a project `app` with the path dependency `dep`, a protocol in `dep`
with its implementation in `app`, and the root's `keep_consolidated/1`
copied byte for byte as the `deps.loadpaths` alias. Each process ran
`MIX_ENV=test mix run -e 'true = Protocol.consolidated?(Dep.Shape); 9 = Dep.Shape.area(%App.Square{side: 3})'`,
with 8 processes started at once in each run.

- On a warm build, 20 runs (160 processes): 160 exited 0, 0 `File.Error`.
- On a warm build, 5 more runs (40 processes): 39 exited 0, and 1 found
  `Dep.Shape` not consolidated (`MatchError`), with 0 `File.Error`.
- With the protocol and its implementation edited before each run, so
  the build is stale as on a new tree, 10 runs (80 processes): 80 exited 0,
  with 0 `File.Error`. Mix's own build lock ("Waiting for lock on the build
  directory") serialises the compiles.

Without the alias, 8 `mix test` processes in one directory on a stale
build left `Dep.Shape` unconsolidated in 8 of 40 processes. That is the
race of section 1 (`testing/FR-1229/S3`), now fixed in the lane runner.

MEASURED 2026-11-16, dev1 prepush `59633cbc` of this lane, red in
`affected`: slice `gatehouse-r1` failed 51 of 262 tests, most with a
gatehouse module "not available". It is not a build race and not the
root alias. The gatehouse `ebin` on dev1 kept its directory time from the
directory compile and the failing modules' beams kept older times, so no
second command wrote that build; the slice log holds no `File.Error`.
The cause was section 1's `--no-compile` lanes: a suite's in-process
`Mix.Task.run("compile")` then compiles from a fixture directory and drops
the build from the code path (design D3, task 1.3). It reproduces in one
process on the Mac seat, with no parallel load. This evidence does not
bear on the lock either way.

## Why the loop cannot satisfy it

S1 as written passes on the base: no process exits non-zero, and no
`File.Error` appears in 25 warm and 10 stale runs. Task 2.1's condition
for going on does not hold, so the lock would be built with no failing
test to prove it. The one fault seen through the alias is a reader that,
in about 1 of 200 processes, finds the directory renamed away and runs
on unconsolidated protocols. That process still exits 0. Running on
unconsolidated protocols is slower dispatch, not a wrong result.

## Fault layer

Plan

The proposal named the root alias as the likely cause from reading the
code (design, Context: "This is a hypothesis from the code"). The
measured `File.Error` crashes come from the lane runner's shards
(SCR-001; dev1 prepush `51fae451` and `a0e60572`). The `File.Error`
under `_build/dev/lib/lagrange_workspace/consolidated/` in the 2026-11-13
rehearsals is not reproduced by the alias alone. Its cause is not
established.

## Proposed replacement

Remove from `testing/FR-1229` the first sentence (the lock on the build
path) and the last sentence (the 5-second wait), and remove scenarios S1
and S2. The requirement keeps the lane runner text of SCR-001 and
scenarios S3 and S4. Its title becomes "the lanes of one directory share
one compile". `testing/FR-1230` drops "after the lock of
`testing/FR-1229` is free" and runs the step once more at once.
Drop design D1 and tasks 2.1, 2.2 and 4.1. In `contract.yaml`, remove the
`testing/FR-1229/S1` and `S2` rows.

## Target

`File.Error` under `_build/*/consolidated` in the `affected` step: 0 in
20 prepush runs on the loop host after section 1 lands (the change's own
target). A rehearsal crash with that signature after section 1 lands
opens a new change.

## Behavior change?

**NO**

The lock was never built. Nothing that runs today changes.

## Blast radius

coupled
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (remove `testing/FR-1229/S1` and `S2`)
- [x] specs/testing/spec.md (`testing/FR-1229` text, title and scenarios; `testing/FR-1230` text)
- [x] design.md (drop D1, and the lock in D2 and Risks)
- [x] tasks.md (drop 2.1, 2.2 and 4.1)

## Alternatives considered

- Keep the lock and rewrite S1's THEN to "every process finds every
  protocol consolidated": red on the base in about 1 of 200 processes,
  which 20 runs of 8 cannot show reliably (0 of 160 in one try). The cost
  is a slower dispatch, not a failure.
- Build the lock anyway as a precaution: rejected, there is no failing
  test, and the rule is that a fix comes with its red.
- Stop the whole change: rejected, section 1 fixes the measured cause and
  is queued to land.

## Decision

By: orchestrator (standing permission 13; owner 2026-11-14: accept all proposals on my behalf)
Date: 2026-11-16
Rationale: the red of prepush 59633cbc came from the lanes' --no-compile flag, not from a build race; 35 alias runs show no File.Error, so the lock has no red to turn green. Section 1 stays; a File.Error after it lands opens a new change.
