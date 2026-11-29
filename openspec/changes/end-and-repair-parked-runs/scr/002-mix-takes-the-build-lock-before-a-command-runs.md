# SCR-002: coding-loop/FR-509 asks a command not to wait on a lock Mix takes before the command runs

Status: accepted

Recommended: accept; state S1 by its outcome (all four exit within 60 seconds and none holds the build lock while its own command runs), and name the claims read as the bound status must meet, since the 7-minute status was the claims scan and not the lock.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-509/S1`
Iterations affected: 0 (found by task 3.1's measurement on `lane/loop-build-lock`, 2026-11-21)
Cost to date on this criterion: $0.00

## Current text

> A command that only reads or records in the loop store
> SHALL NOT wait on the checkout's build lock when the checkout's build is
> current.

and S1:

> - **THEN** all four exit within 60 seconds and none of them waited on the build lock

## Why the loop cannot satisfy it

MEASURED 2026-11-21 (task 3.1, `packages/lagrange_loop` of this
repository, Elixir 1.20.4 on OTP 29, build current): `status`, `inbox` and
`log` started at once each printed Mix's "Waiting for lock on the build
directory" two to four times. The waits happen before any code of
`Mix.Tasks.Lagrange.Loop` runs:

- `Mix.Tasks.Deps.Loadpaths` puts every path dependency in its compile
  list (a path dependency is not fetchable, so it counts as local) and
  takes the build lock to check it, on every run. The Mix CLI runs it to
  find a task that lives in a dependency, which is how a product runs
  `mix lagrange.loop` (RESHER takes the Lagrange packages by path).
- `Mix.Tasks.Compile.All` takes the build lock on every run, a no-op
  included (2.1 s to 3.1 s per no-op `mix compile` here).

So in any checkout with a path dependency, every `mix` command waits
while a sibling command holds the lock for its own no-op check. No change
inside the package can stop the wait that comes before its code. Hypothesis
H1 of design D7 did not hold: no command held the lock during its own
body (the lock read free while `status` ran), and `status`, `inbox` and
`log` start no child `mix` in the caller's checkout. The minutes went
elsewhere: `status` took 9 min 01 s wall at 1.6 s CPU, all in
`Lagrange.Loop.Claims.read/1`, which fetches each claim ref with its own
`git fetch` (144 claims at about 3.7 s each over SSH).

## Fault layer

Spec

The requirement names a mechanism (no wait on the lock) that Mix decides
before the platform's code runs; the outcome a person feels (commands
finish, the holder is named, nothing stands) is reachable.

## Proposed replacement

> Several `mix lagrange.loop` commands started at once in one checkout
> SHALL all finish. No `mix lagrange.loop` command SHALL hold the build
> lock while its own command runs, nor while it waits on a process that
> needs the same lock. `status` SHALL read the change claims of the
> claims remote with one listing and one fetch, whatever their number. A
> command that does wait on the lock SHALL print, within 10 seconds and
> then every 60 seconds, the pid and command line of the process holding
> it, and SHALL take the lock once that process is gone.

and S1:

> #### Scenario: four commands at once on a current build {#coding-loop/FR-509/S1}
> - **GIVEN** a fixture checkout whose build is current and whose claims remote holds 30 claims and answers each fetch slowly
> - **WHEN** `status`, `inbox`, `log` and an `answer` with a stub effect start at once in it
> - **THEN** all four exit within 60 seconds and none of them holds the build lock while its command runs

S2 and S3 stand.

## Behavior change?

**YES**

S1 no longer promises that a command never waits on the lock; a short
wait behind a sibling's no-op check stays. `status` gains a bound on the
claims read that the current text does not state.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (person): the row `coding-loop/FR-509/S1` keeps its id and test
- [ ] specs/coding-loop/spec.md (the replacement text in `coding-loop/FR-509` and S1)
- [ ] design.md (D7 records the finding and the fix)
- [ ] tasks.md (3.2's Oracle: a claims read that fetches per claim hangs S1 past its bound)
- [ ] tests for `coding-loop/FR-509/S1`

## Alternatives considered

- Set `MIX_OS_CONCURRENCY_LOCK=0` for store-only commands. Rejected: Mix
  reads it before the task runs, so only the caller could set it, and it
  turns the lock off for a command that does need to compile.
- Skip the compile in the command when the build looks current. Rejected
  alone: it removes one of the two waits and leaves the one in
  `deps.loadpaths`, at the cost of a staleness check that must match
  Mix's own.
- Send the store-only reads through the long-lived `mix lagrange.loop mcp`
  server, which pays the start once. Kept as the orchestrator's path; a
  person's shell still starts `mix`.

## Decision

By: person (owner, standing item 13)
Date: 2026-11-21
Rationale: accepted as proposed; Mix takes the build lock before any loop code runs, so the requirement states the outcome (no command holds the lock during its own body, all finish) and bounds the claims read that made status take 9 minutes.
