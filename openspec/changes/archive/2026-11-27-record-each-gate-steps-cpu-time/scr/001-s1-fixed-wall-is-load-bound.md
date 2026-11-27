# SCR-001: `testing/FR-1388/S1` fixes the children's wall time, so its CPU floor depends on the machine's load

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: S1's fixture does a fixed amount of work in each child and the step's `cpu_s` is held against the CPU the children report themselves; the requirement text stays.

## Trigger

Signature: flake
Criterion: testing/FR-1388/S1
Iterations affected: 1
Cost to date on this criterion: one review round

## Current text

> - **GIVEN** a fixture step that starts two OS processes, each busy on one core for 3 s, and waits for both
> - **WHEN** the gate runs it
> - **THEN** its `gate_step` event holds a `cpu_s` of at least 5 and a `seconds` of under 5

## Why the loop cannot satisfy it

A child busy for 3 s of wall time gets 3 s of CPU only on a free core.
The review run read `cpu_s` 2.64 on a Mac at load 40 over a ceiling of
21: the children got less than half a core each, so the step really used
about 2.6 s. Fixed work instead of fixed wall time makes the CPU fixed,
but then the wall time grows with the load and `seconds` under 5 fails
in its place. No fixture meets both bounds on a loaded seat.

## Fault layer

Spec

## Proposed replacement

> - **GIVEN** a fixture step that starts two OS processes, each doing a fixed amount of work and printing the CPU time it used, and waits for both
> - **WHEN** the gate runs it
> - **THEN** its `gate_step` event holds a `cpu_s` of at least three quarters of the CPU the processes printed, and they printed at least 4 s

## Behavior change?

**NO**

The requirement and the code are unchanged; only the scenario's oracle
moves from the wall clock to the children's own reading.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] specs/testing/spec.md (S1's three lines)

## Alternatives considered

- Keep the wall-time fixture and skip S1 over a load ceiling. Rejected:
  a scenario that skips on the seats lanes use proves nothing there.
- Lower the floor to 2. Rejected: a reading of one child alone would
  pass it.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; the S1 test on main (step_cpu_test.exs, reported >= 4 and cpu >= 0.75 of it) already uses the children's own reading, so S1's three lines are rewritten to match and the requirement stays.
