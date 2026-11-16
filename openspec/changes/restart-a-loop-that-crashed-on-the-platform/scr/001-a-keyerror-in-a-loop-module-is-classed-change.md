# SCR-001: a KeyError raised in a loop module is classed `change`, so the crash of 2026-11-11 would still end its loops failed

Status: accepted

Recommended: add `KeyError` to the exceptions of `coding-loop/FR-324` that are class `platform` when the first stacktrace frame is a module of the Lagrange packages.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-324` (and through it `coding-loop/FR-325`)
Iterations affected: none yet; found in review before task 1.1 started
Cost to date on this criterion: $0.00

## Current text

> The class SHALL be `platform` when the exception is an
> `UndefinedFunctionError`, a `FunctionClauseError` or a `:badfun` error whose
> first stacktrace frame is a module of the Lagrange packages, when the run's
> process ended with reason `:killed`, or when the loop's unit ended with
> result `oom-kill` or `signal` (`coding-loop/FR-273`). Every other
> exception SHALL be class `change`.

## Why the loop cannot satisfy it

The proposal's goal is that a crash the platform caused does not end a
change as if its own work had failed. MEASURED 2026-11-13 from the loop
store on the loop host (read-only `psql lagrange_loop_dev1`, `crashed`
events): on 2026-11-11 at 04:04 and 04:06 UTC the loops of
`verify-loop-work-on-the-server-and-start-loops-from-the-mirror`
(`b7139089`) and `learn-from-each-incident` (`7b69b696`) crashed with
`** (KeyError) key :proofs not found`. The first stacktrace frame of both is
`Lagrange.Loop.Preflight.shared/2` (`lib/lagrange/loop/preflight.ex:154`),
called from `Preflight.run/2`, `Runner.run/3` and `Watch.guarded/5`. No
code of either change ran: the preflight read a host profile map that lacked
a key the loaded loop code expects, the same new-code-against-old-state shape
as the `UndefinedFunctionError` of 2026-11-12 that the change was written for.
The orchestrator restarted both by hand.

Under the current text both crashes are class `change`, so the loops end
`failed` and the watch never starts them again: implementing `FR-324` exactly
as written leaves this case open, and the change's own metric (no platform
crash needs a hand restart) cannot be met.

## Fault layer

Spec

The requirement's list of platform exceptions is too narrow for the
proposal's intent. The code can only follow the list, so this is not a Code
or Task fault.

## Proposed replacement

> The class SHALL be `platform` when the exception is an
> `UndefinedFunctionError`, a `FunctionClauseError`, a `KeyError` or a
> `:badfun` error whose first stacktrace frame is a module of the Lagrange
> packages, when the run's process ended with reason `:killed`, or when the
> loop's unit ended with result `oom-kill` or `signal` (`coding-loop/FR-273`).
> Every other exception SHALL be class `change`.

With one added scenario:

> #### Scenario: a missing key in a loop module is a platform crash {#coding-loop/FR-324/S3}
> - **GIVEN** a run that raises `KeyError` for key `:proofs` with first frame `Lagrange.Loop.Preflight.shared/2`
> - **WHEN** `Watch.guarded/5` rescues it
> - **THEN** the `crashed` event and the loop carry class `platform`

## Behavior change?

**YES**

A `KeyError` raised first in a Lagrange module moves from `change` (loop
`failed`, never restarted) to `platform` (restarted on changed code or after
the backoff of `coding-loop/FR-325`, at most 3 times, then one inbox item per
`coding-loop/FR-326`). A person decides.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml (add `coding-loop/FR-324/S3` to `platform_crash_test.exs`)
- [ ] specs/coding-loop/spec.md
- [ ] tasks.md (regenerate, do not hand-patch: task 1.1 grades S3 too)
- [ ] tests for coding-loop/FR-324/S3

## Alternatives considered

- Class every exception whose first frame is a Lagrange module as
  `platform`. Rejected: a `MatchError` there can carry the change's own
  state (the two `MatchError` crashes of 2026-11-10 wrap a failed `git
  commit` on the change's branch), so the restart limit could spend three
  runs on a real fault.
- Keep the list and fix `Preflight.shared/2` to tolerate a missing
  `:proofs`. Rejected as the only answer: it closes this one key, while the
  next missing key after a pin move crashes the same way. The fix of the
  function is still worth a task of its own.

## Decision

By: the owner in the orchestrator chat
Date: 2026-11-13
Rationale: accepted as proposed. Applied by the orchestrator under standing permission 12; blast radius contained. contract.yaml change is carried in a patch.
