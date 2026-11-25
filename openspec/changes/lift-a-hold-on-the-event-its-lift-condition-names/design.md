## Context

A loop hold is a store row with target, reason, by and a free-text `lifts` (`packages/lagrange_loop/lib/lagrange/loop/store/hold.ex:46`). Approved `coding-loop/FR-444` has the watch lift holds on a duration, a time or a load. The orchestrator's own holds (a lane waiting for a train, a queue entry waiting for an owner edit, a draft waiting for a dependency) live in its register `~/orch/stewardize-in/holds.md` and its waiter `~/orch/stewardize-in/wait4.sh`, which greps lane reports for `-DONE` and the train events for `LANDED`, `RED` and `CONFLICT` every two minutes.

## Evidence

MEASURED 2026-11-25 by lane stewardize-1125 (report `~/orch/stewardize-1125.md`):

- `holds.md`: 637 lines; 369 state a lift condition; 184 of those name an event (a lane `-DONE`, a train `LANDED` or `RED`, a change landed, merged or archived, a green verdict).
- Decision rows since 2026-11-22 (736 rows, classifier `~/orch/stewardize-work/classify.pl`): hold 19, pause and resume 28, requeue 41; 88 rows in 3.5 days, 22 a day. The orchestrator's own count for the same days: holds 36, pauses and resumes 24, requeues 15.
- Examples of the rule as applied: "On KITCLOSE-DONE: review, run its accept.sh" (lane event), "train31 red on admin_kit: hold hexadv and train14, requeue kitmove2 alone. Lift: train31 verdict" (verdict event), "Lift: 23 archived on main" (archive event), "RESHER pause stays until rspgmax lands" (on-base event).

## Decisions

### D1. Five event kinds cover the register

`on-base:REF`, `verdict:REF:green|red`, `lane:NAME:done|failed`, `archived:CHANGE`, `item:KEY:closed`. Every event line of the register sampled maps to one of them; a train event is `on-base:` of its train ref or `verdict:` of it.

### D2. The steward lifts, the watch does not

The watch's tick decides starts and must stay cheap; event reads touch git refs and the lane records of other hosts. The steward's five-minute pass reads them once for all holds. A hold the steward lifts carries `lifted_by: steward` and its grant; `coding-loop/FR-444` holds stay with the watch.

### D3. What follows a lift needs its own grant

Lifting is kind `hold_lift`. The `--then` act is a second kind (`requeue`, `resume`, `lane_start`); without a grant for it the steward opens one item for the orchestrator. So a grant to lift never widens into a grant to start lanes.

### D4. An unmet event is visible, not silent

An event hold open past 24 hours goes into the daily digest with the value last read, so a typo in a ref name shows within a day.

Owner approval: the owner approved this draft on 2026-11-25 (in chat: "Approve all 6"). Handover order of the six drafts is 1, 2, 3, 6, 4, 5, each step one day in shadow (`coding-loop/FR-497`) before its grant is written to the host policy.

## Risks / Trade-offs

- A lane record from a host the steward cannot reach leaves `lane:` unmet; the digest names the host.
- `on-base:` reads the base the steward's checkout fetched; a stale fetch delays a lift by one pass.
