## Context

The steward's policy is read as literals (`packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex:44`); an entry allows one action kind for one repository on a trigger. The orchestrator acts by standing permissions the owner gave in chat (permission 13: decide process and person-commit by the owner's words; 17: form-only edits of person-approved text), kept in its own notes. The steward's audit row is written in the orchestrator's `decisions.tsv` columns (`packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:14`).

## Evidence

MEASURED 2026-11-25 by lane stewardize-1125 over `~/orch/stewardize-in/decisions.tsv`, the 736 rows dated 2026-11-22 to 2026-11-25 11:22 UTC, classified by the script `~/orch/stewardize-work/classify.pl` (report `~/orch/stewardize-1125.md`):

- 78 rows cite standing permission 13 (as "item 13", "grant 13", "SP13" or "permission 13"); 22 cite permissions 13 and 17; 41 cite the owner's words of a day; 14 cite best practice.
- Rows per day: 343 (11-22), 129 (11-23), 179 (11-24), 85 (11-25 to 11:22 UTC).
- Rule-bound kinds the later drafts hand to the steward: holds and pauses 47 rows, lane reviews 22, queueing 18, lane launches 26, plan items 20, person accepts 90. Each needs a grant id before the steward may act.

## Decisions

### D1. Grants live in the steward policy

One file, the one the steward already reads, under a new key `grants:`. A second file would need its own read, refusals and kill switch. The orchestrator reads the same table through `steward --grants`.

### D2. The kinds are a fixed vocabulary

`kinds:` names act kinds, not free text: today's six actions plus the kinds later drafts add (`hold_lift`, `lane_review`, `queue`, `plan_raise`, `lane_start`, `lane_move`, `person_route`). An unknown kind does not read. A grant `to: orchestrator` may also list `person_clear`; the steward never acts on it.

### D3. A bad entry refuses itself, not the policy

Today a policy that does not read allows nothing. A grant problem is narrower: only the entries resting on the bad grant are refused, each named once in the digest, so one ended grant does not stop the rest.

### D4. The not-granted list is code

As with `Deny` (`packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex:2`): a policy cannot widen it; widening it is a change approved by the owner.

### D5. Owner decision, 2026-11-25

The owner approved all six drafts of lane stewardize-1125 on 2026-11-25, in chat, in these words (glossed into English): "Approve all 6". The two open questions of that lane were settled by the orchestrator under the owner's standing grant to take its picks:

1. `coding-loop/FR-593`: option a. The rule stays as approved, but no grant lists `approve` in the host policy. Reason: it changes nothing approved, keeps approvals off the steward as the owner wants, and the owner can turn the rule on later by writing one grant.
2. The host policy file: option a. The owner writes `/etc/lagrange/steward.exs` through a person converge. Reason: the file is production-adjacent host configuration, and it holds the owner's own words.

Neither answer changes requirement text: `coding-loop/FR-905` already carves `coding-loop/FR-593` out of the not-granted list, and the file is outside the code this change touches.

## Risks / Trade-offs

- Existing host policies have no `grant:` on their entries. Until the owner adds grants they stop acting; the steward is off by default on the hosts today, so nothing running stops.
- The owner's words are glossed into English for the repository-side example; the host file holds the gloss too.

## Open Questions

None.
