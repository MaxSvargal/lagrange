## Why

A contract test is written under `openspec/changes/<id>/contract/` and later
runs from somewhere else: the change folder moves to
`archive/<date>-<id>/`, and its test is promoted to a live path
(`testing/FR-080`, `openspec/specs/testing/spec.md:754-760`). A test that
climbs from its own file with `..` to reach a fixture or the project root
breaks at the first move, and no check sees it:

- `Gatehouse.OpenSpec.ContractTestLocation` checks where a contract test
  sits, "location only"
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/contract_test_location.ex:1-7`).
- `Gatehouse.OpenSpec.ArchivedScenarios` checks the promotion ledger rows
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archived_scenarios.ex:1-7`,
  default list at `open_spec.ex:189`), not what the promoted file reads.

RESHER change `202-finish-retiring-gate-tests`, task 2.1, asks for Lagrange
drafts for the items of D6 of its archived change 192
(`192-retire-own-gate-tooling-tests`, design.md D6, item 4: contract tests
survive the move to `archive/`). RESHER enforces it with its own
`ResherGates.ContractHelpers` and `mix resher.lint.contract`
(`resher@3affbe59:tools/gates/contract_helpers.ex:17-23`, `:77-80`) and a shrinking baseline.

## What Changes

- `mix gatehouse.openspec.check` reports a finding for each line of an open
  change's `contract/*.exs` that builds a path from `__DIR__` or
  `__ENV__.file` and climbs with `..`, naming file and line
  (`testing/FR-1535`).
- `openspec: [tolerated_contract_paths: [...]]` lists existing findings as
  `path:line`; an entry with no finding at that place is itself a finding,
  so the list only shrinks.

## Non-Goals

- Keeping `contract/` in the archive: `testing/FR-080` says an archived
  change keeps none, and that stands. RESHER's archive-wide scan of
  `archive/*/contract` becomes moot once it promotes through the ledger.
- Requiring a `test_helper.exs` per contract directory; that is how RESHER
  runs them, not a platform rule.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1535`, contract tests do not climb from their
  own file.

## Impact

- A new check `Gatehouse.OpenSpec.ContractTestPaths` in the default list of
  `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex`, and the setting.
