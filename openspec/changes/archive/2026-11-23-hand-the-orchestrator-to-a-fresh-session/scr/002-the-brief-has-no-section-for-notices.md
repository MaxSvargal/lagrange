# SCR-002: the brief's section list has no place for notices and digests, while its cap scenario drops notices

Status: accepted

Recommended: add a notices section, holding the open `notice` and `digest` items, between the waiting items and the holds, and keep those items out of the waiting section.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-196`
Iterations affected: 0 (found while implementing task 1.2, `coding-loop/FR-196/S5`)
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL print, in this order, a header (project, base sha, the settings the cycle uses with a hash, and the `rev` of each steerable subject of `coding-loop/FR-207`), the loops and lanes, the merge queue, the items that wait on a decision with their addressee, age and, when they carry one, recommended answer, the holds and the budget block, and the open `plan` entries with the latest decisions, ending with a `state-hash:` line over the body.

> #### Scenario: a body over the cap drops old rows, not waiting items {#coding-loop/FR-196/S5}
> - **GIVEN** 300 notices, 200 decisions, 3 waiting items and `brief_bytes` of 4096
> - **WHEN** `brief --orchestrator` runs
> - **THEN** the notice and decision sections end with `+N more:` naming the command that lists them, the three waiting items are printed whole, and the body is no longer than 4096 bytes

## Why the loop cannot satisfy it

S5 needs a notice section that drops its oldest rows and ends with `+N more:`, but the requirement's ordered list of sections names none. A notice is an inbox item that waits on nobody's decision. It cannot go in the waiting section, because that section keeps every row whole past the cap: 300 notices there would push the body over 4096 bytes, and S5 would fail. Leaving notices out of the brief also fails S5, because there is then no notice section to end with `+N more:`. Task 1.2 prints a `notices:` section between the waiting items and the holds, so S5 passes, but the body's section order is then not the one the requirement lists.

## Fault layer

Spec

The requirement and its own scenario disagree on which sections the body has. The code follows the scenario. Only the requirement's text can bring the list back in line.

## Proposed replacement

> `mix lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL print, in this order, a header (project, base sha, the settings the cycle uses with a hash, and the `rev` of each steerable subject of `coding-loop/FR-207`), the loops and lanes, the merge queue, the items that wait on a decision with their addressee, age and, when they carry one, recommended answer, the open notices and digests, which wait on no decision, the holds and the budget block, and the open `plan` entries with the latest decisions, ending with a `state-hash:` line over the body.

The rest of `coding-loop/FR-196` is unchanged. The cap rule already lets the notices section drop its oldest rows, because a notice is neither an item that waits nor an open `plan` entry.

## Behavior change?

**YES**

The brief gains a section that the requirement does not list, and the `state-hash:` covers its rows. A notice or digest opened or closed now changes the hash, and a client that reads the hash sees that the picture changed. The person decides because what every client sees at the start of a session changes.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/coding-loop/spec.md (the section list of `coding-loop/FR-196`)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `coding-loop/FR-196/S5` (already pass against the proposed text)

## Alternatives considered

Print notices inside the waiting section. Rejected: that section never drops a row, so S5's 300 notices would exceed the cap. It would also mix items a person must decide with items nobody decides.

Leave notices out of the brief and change S5 to drop only decisions. Rejected: a client that starts from the brief would then miss the watch's notices, such as a red verdict or a held breaker, which the brief exists to show.

## Decision

<!-- Left empty until the person decides. `mix gatehouse.needs_person
     --accept <this file>` sets `Status: accepted` and fills the lines;
     otherwise set `Status:` to accepted, rejected or superseded and fill
     them, with `Superseded-by: <SCR path or change>` for superseded. -->

By: person
Date: 2026-11-14
Rationale: accepted as recommended; notices and digests get their own section between the waiting items and the holds, inside the state hash. The orchestrator decided for the owner under standing permission 13 (full autonomy, granted in chat on 2026-11-14). The next lane applies the replacement to the change spec delta before task 3.1.
Applied: 2026-11-14, the replacement text to `coding-loop/FR-196` in this change's `specs/coding-loop/spec.md`, and `coding-loop/FR-196/S5` now names the notices section between the waiting items and the holds and keeps notices out of the waiting items.
