## Why

The owner asked on 2026-11-25 for proposals to move the orchestrator's routine into the platform and hand it to the steward. The orchestrator is a chat session; it decides about 220 acts a day and justifies most routine ones by a standing permission the owner gave in chat. MEASURED 2026-11-25 over the orchestrator's decision log since 2026-11-22 (736 rows, lane stewardize-1125, report `~/orch/stewardize-1125.md`): 78 rows cite standing permission 13, 22 cite permissions 13 and 17, 41 cite the owner's words of a day, 14 cite best practice. None of these grants is written where the platform can read it.

The steward already acts only by a policy file, "the owner's standing grants as data" (`packages/lagrange_loop/priv/steward.example.exs:1`). Each `allow:` entry names an action, a repository and a trigger (`packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex:17`), from six action kinds (`packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex:15`). An entry does not say which grant of the owner it rests on, what the owner said, when, or when it ends. The orchestrator skill tells the session to act where "a standing grant of the person covers" a step (`lagrange@f290e0136a:packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:127`, `:153`) but gives it no list of grants to read. The fixed deny list holds production, product behaviour and guard paths (`packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex:2`); it does not name person steps or pushes outside the mirrors, which the owner keeps off the steward.

Every later handover draft of this lane (holds, lane review, plan events, lane placement, person steps) needs one answer before the steward acts: which grant covers this act. This change is that table.

## What Changes

- **`coding-loop/FR-904`: one grants table names each standing grant and who may use it.** The steward policy gains a `grants:` key. Each grant has an `id` (the owner's number, for example `"13"`), `to:` (`steward` or `orchestrator`), `words:` (the owner's words, in English), `given:` (date), `kinds:` (act kinds from a fixed vocabulary), `repos:` and an optional `ends:` date. Every `allow:` entry names `grant:`; an entry whose grant is missing, ended, given `to: orchestrator`, or does not list the entry's kind is refused when the policy reads, with the entry and the cause in the steward's digest, and the rest of the policy still reads. Every steward audit row names the grant it acted under. `mix lagrange.loop steward --grants` prints the grants with the acts each covered in the last 7 days.
- **`coding-loop/FR-905`: a fixed not-granted list no grant to the steward can widen.** In code, not in the policy: approving a change (other than the fixed rule of `coding-loop/FR-593`), a person step (accept, reject, a commit with `Approved-By: person`), a push to any remote other than the loop's own mirrors, any production row, and the deny list of `coding-loop/FR-368`. A grant `to: steward` that lists one of these kinds does not read. A grant `to: orchestrator` may list person steps; the steward then only routes the item to that session (the person-step queue of this lane's draft `queue-each-person-step-for-the-person-or-a-granted-session`).

## Non-Goals

- Writing the owner's grants: the owner writes the host's policy file `/etc/lagrange/steward.exs` through a person converge (owner decision, 2026-11-25); this change reads it.
- New act kinds: each later draft adds its own kind to the vocabulary.
- Changing what `coding-loop/FR-593` lets the steward approve.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-904` and `coding-loop/FR-905`.

## Impact

- Who writes the host policy: the owner, through a person converge of `/etc/lagrange/steward.exs`; no lane or session writes it. No grant in it lists `approve`.
- `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex`: the `grants:` key, the `grant:` field of an entry, the read refusals.
- `packages/lagrange_loop/lib/lagrange/loop/steward/deny.ex`: the not-granted kinds.
- `packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex`: the grant column.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `steward --grants`.
- `packages/lagrange_loop/priv/steward.example.exs`: grants for the example entries.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`: read the grants with `steward --grants` before citing one.
- Tests: `packages/lagrange_loop/test/lagrange/loop/steward_grants_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `Policy`, `Deny` and `Audit`.

## Consumers

- The steward on the loop host, through `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex`.
  Cost: one key in the host's policy file; an entry without `grant:` stops acting until it names one.
  Escape hatch: `pause --steward` stops every act; the orchestrator keeps acting by hand meanwhile.
- The orchestrator session, through `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`.
  Cost: it cites a grant id from the printed list instead of from memory.
  Escape hatch: an act no grant covers goes to the owner as one question, as today.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Orchestrator decision rows citing a grant not written where the platform reads it | 100 of 736 since 2026-11-22 | 0 |
| Steward audit rows without a grant id | all | 0 |
