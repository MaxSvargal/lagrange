## Context

Renumbering is specified only for drafts (`verification/FR-1031`). For
an approved or in-progress change the trial merge fails, and lanes
under time pressure edited `contract.yaml` directly to clear the
collision. Approval in `Gatehouse.OpenSpec.Approve` already moves
`proposed/contract.yaml` over `contract.yaml` after strict validation,
the status check, escalation and the actor rules (`:person`,
`:orchestrator`, `{:rule, rule}`; `:agent` refused, `:runner` only by
rule). Its status check accepts `draft` and `approved`;
`verification/FR-1103` adds `in-progress` behind `--reapprove`.

## Decisions

### D1. Renumbering writes the proposed contract, never the contract

For a change whose status is `approved` or `in-progress`, the
renumbering step renames the id in the change's `specs/`, `tasks.md`,
`design.md` and the lane's tests as for a draft, and writes
`proposed/contract.yaml` as a copy of `contract.yaml` with the id
renamed in every scenario row. `contract.yaml` stays byte for byte. If
`proposed/contract.yaml` already exists, the rename applies to it, and
the step refuses when the id is absent there. The renumbering commit
holds the move and the proposed contract; the person queue gets one
approve item naming the change and the id map.

### D2. An ids-only approval checks a map, not prose

`--ids-only` computes the id map from the change's spec headings
against the base: each `### Requirement:` id that the base version of
the change named differently, with the same heading text after the id.
It then rewrites `contract.yaml` through that map in memory and
compares it with `proposed/contract.yaml`. Equal, it approves with the
usual actor rules and leaves the status as it was. Different, it
refuses with the first differing line and a `fix:` line naming a full
approval (or `--reapprove` for an in-progress change). Strict
validation still runs.

### D3. The orchestrator may approve an id map

An ids-only approval changes no promise: same scenarios, same tests,
same text under new ids. `:orchestrator` may run it without a person,
which is the point of D2's narrow check; `:runner` may by rule as
today; `:agent` stays refused.

`verification/FR-1031/S2` of the hand-back change stays as written there
and is MODIFIED here (SCR-001, accepted by the owner on 2026-11-09): an approved id taken renumbers
through D1 instead of failing.

`--ids-only` is a loosening: the orchestrator may approve a contract
change with no person, where approval today needs one. The narrow check of
D2 bounds it; allowed by the orchestrator on the owner's behalf under standing grant 13 on 2026-12-03 (task 2.2).

## Reuse record

- `Gatehouse.OpenSpec.Approve` and `ProposedContract` do the move and
  the actor rules; `--ids-only` adds one comparison before them.
- `Gatehouse.OpenSpec.Ids.collisions/1` already decides which change
  renumbers and names the next free id; reservations come from
  `verification/FR-1105`.
- `PersonQueue` already has an `approve` item type; the item's text
  gains the id map.

## Enforcement

`verification/FR-1111` and `FR-1112` scenarios in
`packages/gatehouse_openspec/test/gatehouse/open_spec/renumber_test.exs`
and `approve_test.exs`, run by `package_tests`. The protected-path hook
already refuses an agent's write to an approved `contract.yaml`; this
change gives that refusal a lawful alternative.

## Risks

- A rename that also changes heading text is not ids-only. D2 compares
  heading text after the id, so it falls to a full approval.
- Two lanes renumbering the same approved change: the second finds
  `proposed/contract.yaml` present and applies on top (D1); the
  ids-only check still holds if both maps come from heading renames.

## Open Questions

None.
