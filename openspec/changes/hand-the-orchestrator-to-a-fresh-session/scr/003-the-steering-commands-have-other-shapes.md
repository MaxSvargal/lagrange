# SCR-003: the steering commands of `coding-loop/FR-207` have other shapes in the loop

Status: accepted

Recommended: keep the loop's commands as they are and carry the `rev` on them: the `priority` subject is the list of open changes in priority order, steered by `priority CHANGE N|none --rev R`; the `limits` subject is `limits --turns N|none --rev R`; and `lanes` leaves the subject list until the loop has a command that sets it.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-207`
Iterations affected: 0 (found before task 4.1, `coding-loop/FR-207/S1`, `S6` and `S7`)
Cost to date on this criterion: $0.00

## Current text

> Each steerable subject, namely the `priority` list, the `limits`, the `lanes` count and each ledger entry, SHALL have a `rev`, [...] A steering command (`priority`, `limits`, `lanes`, `ledger put` on a known key) from the MCP server or with `--by orchestrator` SHALL carry the `rev` it read [...]

> #### Scenario: a stale steer is refused with the fresh state {#coding-loop/FR-207/S1}
> - **WHEN** `ann` runs `priority a,b`

> #### Scenario: no rev from a chat is refused {#coding-loop/FR-207/S6}
> - **WHEN** the MCP tool `priority` is called without a `rev`, then the command line runs `priority a,b --by orchestrator` without `--rev`

> #### Scenario: a person at a terminal may omit it {#coding-loop/FR-207/S7}
> - **WHEN** a person runs `priority a,b` on the command line with no `--by` and no `--rev`

## Why the loop cannot satisfy it

The loop has no `priority a,b` and no `lanes` command. `mix lagrange.loop priority CHANGE N|none` writes one change's `priority:` in its metadata in one commit (`coding-loop/FR-055`); there is no form that takes a list and sets the whole order. The lanes count is `loop: [lanes:]` in `.gatehouse.exs`, a committed setting with no command, so nothing steers it at run time. Task 4.1 would have to add a new form of `priority` and a new `lanes` command, both interfaces a person sees, which neither the proposal nor the design names.

## Fault layer

Spec

The requirement names command shapes the loop does not have. The `rev` rule itself does not depend on them.

## Proposed replacement

> Each steerable subject, namely the `priority` order (the open changes that carry a priority, in that order), the `limits` and each ledger entry, SHALL have a `rev`, an integer from 0 that each accepted change raises by 1, printed by `brief` and `status`. A steering command (`priority CHANGE N|none`, `limits --turns N|none`, `ledger put` on a known key) from the MCP server or with `--by orchestrator` SHALL carry the `rev` it read [...]

The rest of the requirement is unchanged. In S1, S6 and S7, `priority a,b` becomes `priority a 1`, and in S1 the value `[b, a]` reads `b 1, a 2`.

## Behavior change?

**NO**

The rule of the requirement stays; only the command shapes in its text follow the loop's commands. No interface is added.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the subject list of `coding-loop/FR-207` and S1, S6, S7)
- [x] tasks.md (task 4.1 drops `lanes` and the list form)
- [ ] tests

## Alternatives considered

Add `priority A,B,...`, which writes `priority: 1..n` to each named change in one commit, and a `lanes N` command stored as a loop setting. Rejected as the default: two new interfaces a person meets, outside the proposal, and a run-time lanes count that would override the committed `loop: [lanes:]`, which the base decides today.

Keep `lanes` as a subject with no command, its `rev` always 0. Rejected: a subject nothing can steer is a line in the brief that never changes and reads as a control.

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By: person
Date: 2026-11-14
Rationale: accepted as recommended; the loop keeps `priority CHANGE N|none` and `limits --turns N|none`, both carry `--rev`, and `lanes` leaves the subject list until a command sets it. No interface is added. The orchestrator decided for the owner under standing permission 13 (full autonomy, granted in chat on 2026-11-14). The next lane applies the replacement to the change spec delta and tasks.md before task 4.1.
Applied: 2026-11-14, the replacement text to `coding-loop/FR-207` in this change's `specs/coding-loop/spec.md`, `priority a,b` read as `priority a 1` in S1, S6 and S7, the S1 value as `b 1, a 2`, and task 4.1 without `lanes` and the list form.
