## Context

The orchestrator ledger (`coding-loop/FR-196`) stores entries of kinds `lane`, `merge`, `decision` and `plan`; `plan` closes at `done` (`packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex:127`). The orchestrator's plan file has columns id, due, kind, where, status, what; its waiter prints `PLAN-OVERDUE` for a lane item past its time with no log, or a bridge item past its time not done.

## Evidence

MEASURED 2026-11-25 by lane stewardize-1125 (report `~/orch/stewardize-1125.md`):

- `plan-items.tsv`: 64 items (54 lane, 9 bridge, 1 person); 10 due on an event (`after-deps`, `after-train33x`, `after-23`, `after-wake`, `after-auditb1`, `after-auditb2`, `after-exit-criterion`, `after-train34`, `after-reqguard-build` among them).
- Decision rows since 2026-11-22 of kind plan or priority: 20 (8, 9, 0, 3 per day). Lane launch rows: 26, many of them a plan item reached ("rehset-launch: full-rehset-1125.txt existed but lane never started; launched on dev1").
- The rule as applied: when the named lanes or changes are on main (or the train landed), launch the item's lane from its brief, or run its bridge.

## Decisions

### D1. The event vocabulary is the holds'

One parser and one read (`coding-loop/FR-906`, `FR-907`); a plan entry is a hold on a future act.

### D2. Raise always, start only under a grant

The item is the record that the event happened; the start is a second act with its own grant, so a plan raise grant does not start agents.

### D3. `raised` is not `done`

The orchestrator (or the lane start) closes the entry; a raised entry stays visible until then.

Owner approval: the owner approved this draft on 2026-11-25 (in chat: "Approve all 6"). Handover order of the six drafts is 1, 2, 3, 6, 4, 5, each step one day in shadow (`coding-loop/FR-497`) before its grant is written to the host policy.

## Risks / Trade-offs

- An event named with a typo never happens; the digest names entries whose ref, change or lane is unknown.
