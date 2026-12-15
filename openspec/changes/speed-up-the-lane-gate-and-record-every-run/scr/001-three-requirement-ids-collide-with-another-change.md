# SCR-001: coding-loop/FR-10018 to FR-10020 are held by two changes

Status: proposed

Recommended: accept; this change's three requirements move to `coding-loop/FR-10146`, `FR-10147` and `FR-10148` (reserved by `mix gatehouse.openspec.id_next coding-loop --count 4` on 2026-12-15), and its five contract rows follow.

<!-- Written by lane lgland-1215, which found the problem making `mix openspec.check` green on main ee965acbfb. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-10018`, `coding-loop/FR-10019`, `coding-loop/FR-10020`
Iterations affected: every push since 2026-12-13 (the GitHub pins pre-push hook runs `openspec.check`)
Cost to date on this criterion: $0.00

## Current text

> openspec.ids.check: `coding-loop/FR-10018 claimed by ask-a-person-only-on-the-escalation-list, speed-up-the-lane-gate-and-record-every-run` (and the same for FR-10019, FR-10020)

`contract.yaml` rows:

> - id: coding-loop/FR-10018/S1, coding-loop/FR-10018/S2 (base_changed_answer_test.exs)
> - id: coding-loop/FR-10019/S1, coding-loop/FR-10019/S2 (memory_hold_test.exs)
> - id: coding-loop/FR-10020/S1 (lane_protocol_test.exs)

## Why the loop cannot satisfy it

Both changes were drafted on 2026-12-13 three hours apart and took the same three ids; both are approved and both contracts list them. `ask-a-person-only-on-the-escalation-list` took them first (11:24 against 14:28) and more code cites its ids (`Lagrange.Loop.Blocked`, `Reap`, `Watch`), so this change moves. Its spec delta, proposal, tasks, test tags and code comments now name the new ids (lane lgland-1215); only `contract.yaml`, which `readonly` protects, still names the old ones.

## Fault layer

Contract

The ids are bookkeeping; the requirements' text and tests are unchanged.

## Proposed replacement

> - id: coding-loop/FR-10146/S1, coding-loop/FR-10146/S2 (base_changed_answer_test.exs)
> - id: coding-loop/FR-10147/S1, coding-loop/FR-10147/S2 (memory_hold_test.exs)
> - id: coding-loop/FR-10148/S1 (lane_protocol_test.exs)

## Behavior change?

**NO**

Only the ids change; each row keeps its test and app, and each requirement keeps its text.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md
- [x] tasks.md
- [x] tests for coding-loop/FR-10146, FR-10147, FR-10148

## Alternatives considered

Moving the ids of `ask-a-person-only-on-the-escalation-list` instead: it took them first, has seven contract rows against five, and its ids are cited in six modules and three tests against two modules and three tests here.

## Decision

By:
Date:
Rationale:
