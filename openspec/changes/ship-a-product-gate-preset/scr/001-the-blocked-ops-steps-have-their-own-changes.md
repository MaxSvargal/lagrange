# SCR-001: task 4.1's blocked ops steps belong to two later changes

Status: accepted

Recommended: accept: task 4.1 no longer lists `test_put_env`, `merge_check`, `main_failures` or `migration_layers` as its own blocked work; behaviour NO.

Covers: openspec/changes/ship-a-product-gate-preset/tasks.md#4.1

## Trigger

Signature: contradiction
Criterion: `testing/FR-1136`
Iterations affected: 1 (task 4.1's partial pass recorded these as blocked by size)
Cost to date on this criterion: not recorded

## Current text

`tasks.md`, task 4.1, its note:

> Blocked (size, not moved in this pass): `platform_mechanics` (528 lines), `adapter_readers` and `consumption_rows` (...), `host_environment` (...), `source_rules/core` (mixes product paths with framework seams), and the generic steps `test_put_env`, `merge_check`, `main_failures`, `migration_layers`, `context_exports` (about 800 lines of ops steps in both repos, not source rules).

## Why the loop cannot satisfy it

Task 4.1 is about source rules (`testing/FR-1136`). The four ops steps named are not source rules, as the note says, and they are now specified elsewhere: `test_put_env` by `move-the-gate-engines-into-gatehouse` (its diff evidence and task 4.2), and `merge_check`, `main_failures` and `migration_layers` by `move-the-suite-ledgers-into-gatehouse` (`testing/FR-1199`, `FR-1200`, `FR-1202`). Left in 4.1, they hold 4.1 open for work it cannot verify by `FR-1136/S1`.

## Fault layer

Task

Plan-level only in that the note names work another change owns; the requirement is unchanged.

## Proposed replacement

Task 4.1's note, last clause:

> and `context_exports` (an ops step, not a source rule). `test_put_env` moves under `move-the-gate-engines-into-gatehouse`; `merge_check`, `main_failures` and `migration_layers` under `move-the-suite-ledgers-into-gatehouse`.

## Behavior change?

**NO**

No rule or step changes; the note stops claiming four steps as this task's work.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/
- [x] tasks.md: task 4.1's note
- [ ] tests

## Alternatives considered

- Leave the note. Rejected: two plans then claim the same steps, and whichever lands second re-plans against moved files.

## Decision

By: person (owner), through the orchestrator under standing permissions 1, 12 and 13
Date: 2026-11-22
Rationale: Accepted as proposed. `move-the-gate-engines-into-gatehouse` task 4.2 and 5.1 carry `test_put_env`, and `move-the-suite-ledgers-into-gatehouse` tasks 2.1, 2.2 and 3.1 carry `merge_check`, `main_failures` and `migration_layers`, so task 4.1 keeps only source-rule work it can verify by `testing/FR-1136/S1`. Applied to `tasks.md` task 4.1, its note.
