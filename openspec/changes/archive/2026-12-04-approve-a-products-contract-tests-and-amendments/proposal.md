## Why

A product cannot use `mix gatehouse.openspec.approve` for its contracts
today, so RESHER keeps its own 546-line approve task. Four gaps in
`Gatehouse.OpenSpec.Approve` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex`)
make the copy necessary:

- **A silent no-op.** The task moves a proposed contract only when
  `openspec: [proposed_contract:]` is set. A product whose `.gatehouse.exs`
  has no such setting, as RESHER's has none, gets "approved" printed and
  the status set, while `proposed/contract.yaml` stays where it was. The
  change then reads as approved with no `contract.yaml`.
- **Contract tests do not move.** A product contract can carry its tests
  beside it, `proposed/contract/*.exs`, which must become `contract/`
  with the yaml. Only the yaml moves.
- **An amendment is not checked.** `--reapprove` (`verification/FR-1103`),
  and an approval of an `approved` change, overwrite `contract.yaml` with
  the proposed one. An amendment can drop an approved scenario, change
  its test, or empty an approved test file, and nothing notices.
- **Narrowing has no path.** When a person decides that an approved
  contract loses a scenario, a section or a test, no command records that
  decision; the only way is a hand edit of `contract.yaml`, which the
  read-only rules forbid.

A product contract is a superset of Lagrange's: RESHER adds the
top-level keys `resources`, `non_goals`, `escape_hatches` and
`coverage_keys`, and its `scenarios:` entries carry the same `id:` and
`test:`. `Gatehouse.OpenSpec.Contract.parse/1` already keeps every
top-level key, so the approve task can read both.

## What Changes

- **A proposed file the approval would not move is refused**
  (`verification/FR-1210`): with the setting absent, a change holding
  anything under `proposed/` is refused with a `Gatehouse.Refusal` key
  naming the missing setting, instead of being reported approved.
- **A proposed contract's test directory moves with it**
  (`verification/FR-1211`): a new `openspec: [proposed_contract_dir:]`
  setting; its files move to `contract/` in the same write as the yaml,
  and a first approval is refused when `contract/` already exists.
- **An amendment only widens** (`verification/FR-1212`): when a change
  already holds a `contract.yaml`, the proposed one must keep every
  approved scenario with its `id`, `test` and `app`, keep every other
  approved section unless a comparator judges the change additive, and
  only add to the approved test files. The comparator is a behaviour,
  `Gatehouse.OpenSpec.ContractComparator`, with a line-order default; a
  product may name its own module (an AST rule for ExUnit files) in
  `openspec: [contract_comparator:]`. A new
  `openspec: [reapprove_statuses:]` setting lets a product amend an
  `implemented` change. The commit carries `Approval-Kind: amendment`.
- **A person narrows by an accepted SCR** (`verification/FR-1213`):
  `--narrow` approves a narrowing only for a person, only for one change,
  and only when an accepted SCR in its `scr/` covers every narrowed
  scenario, section and file. The commit carries
  `Approval-Kind: narrowing`; the orchestrator, an agent and the runner
  are refused.

Everything the task does today stays: the actor rules and escalation of
`verification/FR-1008`, `--check`, `--reapprove`, the readiness report of
`verification/FR-1178`, the friction ledger of `verification/FR-1106`
and the `fix:` lines of `verification/FR-1102`.

## Non-Goals

- Retiring RESHER's copy. That is a RESHER change once this one lands:
  set the four settings and delete the task.
- Changing what a first approval checks, or the escalation list.
- A narrowing without a person, or a narrowing by the orchestrator under
  a standing rule.
- Approving `verified` or `archived` changes in Lagrange: the default of
  `reapprove_statuses:` keeps today's set.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: four requirements are added, `verification/FR-1210` to
  `verification/FR-1213`.

## Impact

- App: `gatehouse_openspec` only. No resource; the proposed contract
  lists none.
- Code: `Gatehouse.OpenSpec.Approve`, `Mix.Tasks.Gatehouse.Openspec.Approve`
  (`--narrow`), the settings of `Gatehouse.OpenSpec` (three keys), a new
  behaviour `Gatehouse.OpenSpec.ContractComparator` and its default
  `Gatehouse.OpenSpec.ContractComparator.Lines`, new rows in
  `packages/gatehouse/priv/refusal_fixes.tsv`.
- Existing behaviour that changes on purpose: an approval that reported
  "approved" while leaving `proposed/` unmoved now refuses; an amendment
  that drops or rewrites approved content now refuses.
- `openspec/specs/verification/spec.md` grows by about 7,000 bytes at
  archive, from about 152,000 under the 160,000 cap.
