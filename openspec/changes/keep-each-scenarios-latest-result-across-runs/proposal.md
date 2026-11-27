## Why

A product that reports scenario coverage needs each scenario's latest result
across partial runs: precommit runs only the affected files, and test lanes
run side by side. The kit's report gives one row per test of one run, and
reads one tag:

- `LagrangeTestKit.ScenarioReport` appends rows to `LOOP_REPORT` for one run
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/scenario_report.ex:1-14`,
  `:24-34`); nothing merges a run into earlier results.
- It names the scenario from `tags[:scenario]` only, and writes a list with
  `inspect` (`scenario_report.ex:95-98`), so a test that grades two
  scenarios is one unreadable cell.

RESHER change `202-finish-retiring-gate-tests`, task 2.1, asks for Lagrange
drafts for the items of D6 of its archived change 192
(`192-retire-own-gate-tooling-tests`, design.md D6, item 5: the criterion
formatter). RESHER's `ResherGates.CriterionFormatter` reads the `:criterion`
tag, a string or a list (`resher@3affbe59:tools/gates/criterion_formatter.ex:61-67`), and
merges each run under a lock into `_build/<env>/criteria.json`, keeping the
worst result per scenario and every scenario the run did not touch
(`:116-121`), which `mix resher.coverage` reads.

## What Changes

- `tests: [scenario_tags: [:scenario]]` names the tags that carry scenario
  ids; a list value counts as one id per element (`testing/FR-1536`).
- With `tests: [scenario_results: PATH]`, the report merges each run into
  `PATH`, a JSON map of scenario id to `{result, at}`: the worst result of
  this run for each scenario it ran, the earlier entry for each it did not.
  Lanes that finish together each merge under a lock and lose no entry.

## Non-Goals

- Reading `# protects:` headers: RESHER's formatter does not either; its
  header rule is a source rule (`let-a-product-configure-its-text-and-source-rules`,
  approved).
- A coverage report command; a product reads the file.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: adds `testing/FR-1536`, configurable scenario tags and the
  merged latest-result file.

## Impact

- `packages/lagrange_test_kit/lib/lagrange_test_kit/scenario_report.ex`,
  `packages/gatehouse/lib/gatehouse/tests/settings.ex` (two keys).
