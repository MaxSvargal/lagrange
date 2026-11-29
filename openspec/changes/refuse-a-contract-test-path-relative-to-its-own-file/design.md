## Context

`testing/FR-080` moves a graded behaviour's test out of the archived change
into a live file named by the promotion ledger. Both moves (archive rename,
promotion) change the directory a contract test runs from. Paths taken from
the project root (`File.cwd!/0`, `Mix.Project.app_path/0`) or from
`__DIR__` without `..` (a fixture beside the test, which moves with it)
survive; a `..` climb from the test's own file does not.

## Decisions

### D1. The finding

A line of `openspec/changes/*/contract/**/*.exs`, comments stripped, that
holds `__DIR__` or `__ENV__.file` and a `".."` path segment is a finding:
`<path>:<line>: a contract test climbs from its own file; take the path from
the project root`. RESHER's two regexes (`resher@3affbe59:tools/gates/contract_helpers.ex:77-80`)
are the tested form.

### D2. The ratchet

`tolerated_contract_paths:` follows `tolerated_contracts:` of
`ContractTestLocation` (an entry naming a missing finding is a finding), so a
product adopting the check lists its present findings and can only remove
them.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/contract_test_location.ex:1-7`:
  "This checks location only."
- `openspec/specs/testing/spec.md:754-760`: `testing/FR-080`, an archived
  change keeps no `contract/`; the promoted test lives elsewhere.
- RESHER `resher@3affbe59:tools/gates/contract_helpers.ex:17-23` (scans open and archived
  `contract/` dirs) and `:77-80` (`relative_path?/1`), on RESHER origin/main
  `3affbe59`; RESHER archived change 192, design.md D6 item 4, inventory row
  `test/gates/contract_helpers_test.exs ... MOVE 202:2.1`.
