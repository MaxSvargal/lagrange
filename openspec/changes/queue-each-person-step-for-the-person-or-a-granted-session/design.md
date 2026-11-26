## Context

A lane's `accept.sh` (for example `~/orch/kitclose-work/accept.sh`) checks the lane tip, applies prepared patches, commits each with `Approved-By: person` and the owner's words, pushes back to the lane branch, and asks for a requeue. The orchestrator runs it under standing permission 13 after reading the patches. Approved `verification/FR-1118` and `FR-1119` define the person file and its cross-branch listing; `mix gatehouse.needs_person` exists on main.

## Evidence

MEASURED 2026-11-25 by lane stewardize-1125 (report `~/orch/stewardize-1125.md`):

- 9 `accept.sh` files in dev2 lane work directories (advwatch2, deporder, gatefix, holdfix, kitclose, landfix, rs207, rspgmax2, speedtails), none in a change's `person/` directory.
- Decision rows since 2026-11-22 classified person accept or grant 13: 90 (44, 14, 17, 15 per day); 78 rows cite permission 13. The orchestrator's own count: 38 person accepts.
- The rule as applied: lane done and reviewed, patches read, tip equal to the one the script expects, run the script as the person under permission 13, requeue the branch. The first two steps are the review draft's; the run is the person's; the tip check and the requeue are routine.

## Decisions

### D1. Route, never clear

The steward's only acts on a person item are opening it, marking it stale, closing it when the answer commit is on the branch, and requeueing. Clearing is the person's or a session's under a grant `to: orchestrator`.

### D2. Expect-Tip makes staleness a fact

A script today exits 4 on a moved tip, after the orchestrator already spent the turn. The manifest line lets the steward mark the item before anyone runs it.

### D3. Loose scripts are named, not refused

A lane that writes `accept.sh` still hands back; the item tells the orchestrator the step is outside the list, so the habit shows in a count.

Owner approval: the owner approved this draft on 2026-11-25 (in chat: "Approve all 6"). Handover order of the six drafts is 1, 2, 3, 6, 4, 5, each step one day in shadow (`coding-loop/FR-497`) before its grant is written to the host policy.

## Risks / Trade-offs

- An item a person cleared on another clone is closed only when its commit reaches the branch; the listing shows it open until then.
