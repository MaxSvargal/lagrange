## Context

`Gatehouse.OpenSpec.Land.enqueue/3` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`) writes an entry with its branch, change, head and lane, plus its own `approve` names. The supersede of `coding-loop/FR-953` removes ancestor entries in the same call and keeps no field of them.

## Decisions

- **D1. Union, not replace.** The new entry is a descendant of the old head, so everything the old entry asked to approve is still unapproved on main unless main now carries it. Union in first-seen order keeps the train's approve order stable.
- **D2. Drop names main already carries.** An approval already on main would be a repeat for the train (`coding-loop/FR-852`); the carry skips it.
- **D3. Say what was carried or dropped.** The supersede record lists the names, so an orchestrator reads one line instead of comparing two entries. *Alternative:* only warn. Rejected: the 2026-11-26 loss was a warning nobody was shown; the ask allowed either, and the carry is cheaper than a requeue by hand.

## Evidence

- Orchestrator report 2026-11-26: `supfix-1126` queued without the 7 approvals of its predecessor; requeued by hand. The trainq events log is on the lander host, outside this repository.
- `openspec/changes/supersede-queued-ancestors-and-lift-holds-when-their-cause-lands/proposal.md` states what a supersede records (new entry, reason) and no field it carries.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43` writes the entry and reads no other entry's fields.

## Risks / Trade-offs

- [A name carried that the new head already fixed] -> the train's approve step is idempotent for a change main carries (D2).
