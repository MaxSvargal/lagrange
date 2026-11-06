## Context

The loop reports in three ways today: `status` (now, one tenant),
`report` (a period, every run, `coding-loop/FR-024`) and the idle
digest (`coding-loop/FR-025`, the inbox once per base commit when
nothing can start). All three assume one person. A team host has
several people and several tenants, and `give-each-capability-an-owner`
gives each item its persons (`coding-loop/FR-175`). This change puts
the existing figures in front of each person once a day.

## Goals / Non-Goals

Goals: one command and one scheduled push that tell a named person what
waits on them and what their loop did since they last heard. Non-Goals
are in the proposal.

## Decisions

### D1. Assembled from existing computations

`Lagrange.Loop.Digest.build/3` calls the functions behind `report`
(`coding-loop/FR-024`), the metrics rollup (`coding-loop/FR-069`), the
pace (`coding-loop/FR-062`), the inbox filter (`coding-loop/FR-175`)
and the person queue (`verification/FR-1065`), and adds nothing but the
selection by person and period. So a digest number can never disagree
with `report` for the same period (`coding-loop/FR-178/S2`).

### D2. The period runs from the last digest sent

A fixed 24 hours would drop what happened while a send failed or the
loop was down, and repeat what a person already read after a manual
`--since`. The period starts where the last sent digest ended, read from
the run events, so every event is in exactly one sent digest.

### D3. A command, like `on_wait`

Where a digest goes (mail, a chat channel, a file) differs per team.
`on_digest` takes JSON on standard input as `on_wait` does
(`coding-loop/FR-010`), so a team reuses the script it already has.

### D4. Empty digests are not sent

A daily message that says nothing teaches people to ignore it. An empty
digest is not sent and does not end the period, so the next sent one
covers the quiet days too.

## Alternatives rejected

- **Extend `coding-loop/FR-025`.** It is an idle signal for the
  orchestrator, triggered by the queue, not the clock; making it
  per-person and daily would change when the orchestrator hears.
- **A host-level digest across tenants.** Needs a reader with every
  tenant's run events, which crosses the tenant boundary the host keeps;
  left as an open question.

## Enforcement

- `coding-loop/FR-178/S2` compares the digest with `report` over the
  same events.
- The sent marker is a run event, read by the watch before sending
  (`coding-loop/FR-179/S2`).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `report` computation (`coding-loop/FR-024`) | Reused for landed and parked changes and their cost. |
| Metrics rollup (`coding-loop/FR-069`) and pace (`coding-loop/FR-062`) | Reused. |
| `inbox --for person NAME` (`coding-loop/FR-175`) | Reused for the items. |
| `PersonQueue --person` (`verification/FR-1065`, `verification/FR-1137`) | Reused for the repository's items. |
| `on_wait` invocation (`coding-loop/FR-010`) | Reused for `on_digest`. |
| Idle digest (`coding-loop/FR-025`) | Unchanged. |

## Risks / Trade-offs

- A person on several tenants gets several digests; three short ones a
  morning is acceptable for a small team and avoids crossing tenants.
- Time zone: one per host. A team across zones sets `at:` for the
  earliest riser.

## Migration Plan

No product sets `digest:` today; the command works without it.

## Open Questions

- Per tenant (this draft) or one combined digest per person across the
  host's tenants, which needs a host-level reader.
