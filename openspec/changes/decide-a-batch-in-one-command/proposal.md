## Why

On 2026-12-29 the person approved the contracts of three RESHER changes in chat. Two hand-written shell files later none was approved. The approval of the three went into one commit, and the product's `readonly` step passes one change per commit. Approved one at a time, each commit meets the full `precommit`, which stays red until the third lands. `mix gatehouse.openspec.approve --check` said yes to all three, because it does not ask the commit's gate. An amendment repeats the approved contract, and `Gatehouse.OpenSpec.ProposedContract` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/proposed_contract.ex:1`) refuses it for the approved rows that name a `contract/` test. `mix gatehouse.person` already runs a person's steps from a file, but it knows neither an approval nor an instructed commit and has no dry run, so the orchestrator wrote shell instead.

## What Changes

- **`verification/FR-9170`: the `readonly` step also passes an approval that is staged and not committed yet**, for one change or several, by the replay of `verification/FR-9156` over HEAD. A product's own step can call the same public function.
- **`verification/FR-9171`: an amendment may repeat what is approved.** A row of a proposed contract that equals the approved row is not judged again by the entry rules.
- **`verification/FR-9172`: one approval of several changes is one commit and one gate run, and `--check` asks that gate too.** Proposals not committed yet are committed first by the same command.
- **`coding-loop/FR-2163`: a runbook takes `approve` and `instruct` steps, `--dry-run` runs the whole file on a throwaway clone, and a second run skips the steps already done.**

The first three parts are in the package `gatehouse_openspec`, the runbook is in `gatehouse`.

## Non-Goals

- A new way to approve: who may approve what stays with `Gatehouse.OpenSpec.Approve`.
- Trusting a trailer, an author or an environment switch as an approval.
- Moving RESHER's own readonly step: RESHER does that after its pin raise (its change 183).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9170`, `verification/FR-9171`, `verification/FR-9172` (added).
- `coding-loop`: `coding-loop/FR-2163` (added).
