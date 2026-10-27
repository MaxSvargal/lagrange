---
id: OPEN-NNN
state: open          # draft | open | answered | applied
opened: YYYY-MM-DD
change: <change-id or "backlog">
blocks: [<change-ids>]
arbiter: agent | agent-logged | human | architecture-review
behavior_change: unknown | yes | no
---

# <The decision, phrased as a question>

<!-- Clarification, not escalation. Questions are authored before or during
     proposal. An implementer that wants to ask a question has found a
     spec-layer fault — that is an SCR, not this. File to:
     openspec/questions/NNN-slug.md, where NNN is the number in `id` above.
     See openspec/questions/README.md for why that path does not encode the
     change. -->

## Why this blocks

<What cannot be decided downstream without an answer. If work can proceed
and the answer only affects a detail, this is an assumption to record, not
a question to ask.>

## Options

### A. <label>
<What it means. The tradeoff, concretely — not "more flexible" but what
becomes possible and what becomes harder.>

### B. <label>
<...>

### C. <label>
<...>

## Recommendation

<A, B, or C, with one sentence of reasoning. Always recommend — an
unrecommended question makes the human do work you already did.>

---

## Answer

<!-- Filled by the arbiter. Chosen option, plus any constraint that came
     with the choice. -->

**Chosen:**
**Rationale:**
**Answered by / date:**

## Applied to

<!-- REQUIRED before state moves to `applied`. Which artifact now carries
     this decision — contract.yaml, a spec requirement, an ADR. An answered
     question that never landed in an artifact is a decision that exists
     only in someone's memory. -->

- [ ] <artifact path>
