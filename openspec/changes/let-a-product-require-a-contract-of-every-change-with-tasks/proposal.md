## Why

A product whose task gate needs a contract for every task cannot ask the
platform's approval to enforce that, because the platform's rule exempts
`skip_specs: true` and has no way to say "this change needs no contract":

- `contract_refusal/3` refuses only when `skip_specs` is not `"true"`, the
  change has tasks, and neither the proposed contract nor `contract.yaml`
  exists (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:176-187`,
  `verification/FR-1187`). The exemption is fixed in code.
- `openspec:` settings have no key for it
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:25-45`), and
  `Gatehouse.OpenSpec.Metadata.text/2` reads any key of `.openspec.yaml`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex:26`) but
  the approval reads no key that declines a contract.

RESHER change `224-refuse-approval-without-a-contract`, design.md D4
(request P1), asks for exactly this: the rule configurable so a product
requires a contract also with `skip_specs: true`, and a key that declines a
contract. RESHER's own approval task does it locally (224, D1 to D3); its
draft 200 cannot replace that task with the platform's until this exists
(224, task 2.2). MEASURED 2026-11-23 in 224's design: four approved RESHER
changes with tasks and no contract (202, 220, 221, 222); the first task run
of 220 was parked by the product's contract check.

## What Changes

- `openspec: [contract_required: :tasks]` (`verification/FR-1396`): the
  approval refuses every change with at least one task line and no contract,
  `skip_specs: true` or not. The default, `:unless_skip_specs`, keeps
  today's rule.
- `contract: none` in a change's `.openspec.yaml` declines a contract: the
  approval passes with the note `contract: none` instead of refusing, and
  refuses a change that declares it and also holds `contract.yaml` or the
  proposed contract.

## Non-Goals

- Changing what a contract holds, or the ticked-without-contract check
  (`verification/FR-1142`).
- The product's task gate reading `contract: none`; RESHER does that in its
  own `resher.contract.verify` (224, task 2.1).
- The coder's ask for a contract approval
  (`ask-no-contract-approval-without-a-contract`, draft on
  `draft/answer-defects-1122`); it reads `skip_specs` for its brief and
  could read `contract: none` later.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: adds `verification/FR-1396`, a product's choice of which
  changes need a contract, and the `contract: none` declaration.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`
  (`contract_refusal/3`), `open_spec.ex` (the setting and its doc).
- No product changes behaviour until it sets `contract_required: :tasks`;
  `contract: none` is read only then and in the both-present refusal.
