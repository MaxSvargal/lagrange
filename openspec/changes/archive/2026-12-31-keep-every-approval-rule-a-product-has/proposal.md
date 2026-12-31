# Keep every approval rule a product has

## Why
A product that drops its own approval task for `mix gatehouse.openspec.approve` loses three rules it enforces today. An amendment may rewrite an approved scenario's `what:`, because `Gatehouse.OpenSpec.Approve.Plan` compares `id`, `test` and `app` alone (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex`). An in-progress change whose `proposed_contract_dir:` is empty reads approved while nothing moves. The task has no flag for the `Co-Authored-By:` line the product's commits carry (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex`).

## What Changes
- An approved scenario is compared by every key it has.
- A `proposed_contract_dir:` that is a file or holds no file refuses the approval, with or without a proposed contract.
- `--trailer "Co-Authored-By: ..."`, repeatable, and no other key.
- Tests prove three rules `main` already has: `autonomy: human` is a person's to decide (`verification/FR-1115`), a late test moves alone and leaves `contract.yaml` (`verification/FR-1117`), and the approval commit holds only what the approval wrote (`verification/FR-9172`).

## Non-Goals
- Nothing refused today passes. A tests-only amendment that replaces an approved test stays refused (`verification/FR-1117/S2`); `scr/001` puts the question.
- No third comparator callback: equality of a key needs no product rule.

## Capabilities
### New Capabilities
None.
### Modified Capabilities
- `verification`: `verification/FR-12278`, `verification/FR-12279`, `verification/FR-12280` are new.

## Impact
`Gatehouse.OpenSpec.Approve.Plan`, `mix gatehouse.openspec.approve`. An amendment that rewrites another key of an approved scenario is refused from now on: it needs `--narrow` and an accepted SCR, as a moved test does.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| product_approval_rules_missing | 3 | 0 | the scenarios of this change |
