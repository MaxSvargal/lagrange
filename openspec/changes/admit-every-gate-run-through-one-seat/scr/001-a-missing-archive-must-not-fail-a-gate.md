# SCR-001: a missing seat archive must not fail a push or a gate

Status: accepted

Recommended: accept; without the archive, or with one at another version, the door warns once naming `mise install` and the alias goes on unseated.

<!-- Written by the lane implementing admit-every-gate-run-through-one-seat. -->

## Trigger

Signature: contradiction
Criterion: `gates/FR-058` and its scenario `S3`, against the product
rule that a person's action is never refused over a defect the platform
can tolerate
Iterations affected: task 2.1
Cost to date on this criterion: $0.00

## Current text

> A missing archive, or one at another version, SHALL stop the alias
> with exit 75 naming `mise install`.

> - **THEN** it exits 75 naming `mise install`, and no step runs

## Why the loop cannot satisfy it

With the door form in Lagrange's `openspec.check` alias, the pre-push
hook of every non-trunk push exits 75 on a machine that has not run
`mise install` since the hook was added, and so would every gate that
takes the door form. The missing archive harms no one: the run only goes
unadmitted, as a plain `mix gatehouse.run` does today.

## Fault layer

Spec

## Proposed replacement

> Without the archive, or with one at another version, the door SHALL
> print one warning naming `mise install` and the alias SHALL go on
> unseated, so no push or gate fails for it.

> - **THEN** it prints one warning naming `mise install`, runs every step unseated and exits 0

## Behavior change?

**YES**

`gates/FR-058/S3` now expects exit 0, one warning and the step run; the
door no longer exits 75.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [x] specs/gates/spec.md: the `gates/FR-058` sentence and `S3`
- [x] design.md: the two risks lines and "Failure and degraded mode"
- [x] tasks.md: task 2.1's note
- [x] tests: `gates/FR-058/S3` in `gatehouse_door_test.exs`

## Alternatives considered

- Keep exit 75 and install the archive from `mix setup`. Rejected: a
  machine that skipped both still fails every push.

## Decision

By: orchestrator (process)
Date: 2026-11-24
Rationale: a machine without the installed archive must never fail a push or a gate; it runs the command unseated in-process and prints one warning naming `mise install`.
