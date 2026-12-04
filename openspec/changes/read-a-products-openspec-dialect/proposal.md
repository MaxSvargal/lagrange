## Why

RESHER is moving its gates onto `gatehouse` and `gatehouse_openspec` (its
OPEN-348, option B). Its `openspec/` tree is valid for the OpenSpec CLI but
written in its own dialect, and four checks misread it:

- **Requirement ids.** RESHER writes `### Requirement: process-waits/FR-001 Title`,
  with no backticks. `Gatehouse.OpenSpec.Ids` reads an id only in backticks
  (`ids.ex:29`), so it finds no RESHER requirement and passes.
  `ScenarioLinks` reads requirements the same way (`scenario_links.ex:14`).
- **Change metadata.** RESHER's `.openspec.yaml` holds `x-status:`,
  `x-depends-on:`, `x-blast-radius:` and `x-autonomy:`. `Status` reads
  `status:` and would fail on each of RESHER's 82 changes. Plain keys
  validate under RESHER's own schema, so RESHER renames its `x-*` keys
  once and the package reads one set of names (design.md, Deferred).
- **Test keys.** RESHER keys a test with `@tag criterion: "sales-orders/FR-001/S1"`.
  `Gatehouse.Tests.SuiteChecks` reads only `scenario:` and `subject:`
  (`suite_checks.ex:611`), so every RESHER test is unkeyed.
- **Schemas.** RESHER's `openspec/schemas/` is a directory holding its
  `resher` schema. `mix gatehouse.openspec.check` first runs
  `gatehouse.openspec.schemas`, which raises when that path is a directory
  (`schemas.ex:42`). No check runs.

A fifth gap is not about RESHER's tree. `Gatehouse.DocRules` finds a rule
paragraph by English words (`doc_rules.ex:32`). RESHER's agent docs are in
Russian, so the check finds no rules and passes.

RESHER cannot rewrite the rest of its tree to fit. `openspec/specs/**` is
read-only to its agents, and its wave-0 tests are the oracle of its move to
Lagrange and are not edited. Change metadata is neither, so it is renamed.

Depends on: `stop-the-gates-reporting-green`, whose rule that a check which
could not reach its verdict is not `ok` this change extends to a check that
read nothing.

## What Changes

- A requirement heading's id is read with or without backticks.
- `Gatehouse.OpenSpec.Metadata` reads change metadata with a YAML parser
  and writes one key in place, for the commands that change metadata
  (approve, `--fix`). `openspec: [proposed_contract:]` names where a draft
  keeps its contract before approval.
- `tests: [key_tags: [:criterion]]` names the tags that key a test. The
  default stays `[:scenario, :subject]`.
- `gatehouse.openspec.schemas` links each shipped schema under
  `openspec/schemas/<name>` when `openspec/schemas` is a directory, and
  never replaces a directory.
- `docs: [rule_words: ~r/.../]` replaces the English rule words.
- A check that read no input from a tree it was pointed at reports
  `warned` and says what it read nothing of: no requirement, no change, no
  keyed test, no rule paragraph.

## Non-Goals

- A product-specific vocabulary in the package. Every setting is generic: a
  tag list, a word pattern.
- A metadata key map. A product writes the platform's key names
  (design.md, Deferred).
- Rewriting a product's tree, or a codemod for it. A command writes one
  key at a time and leaves the rest of the file as it was.
- A product's own process rules, such as a punctuation ban or a source
  provenance check. They stay `source_rules:` modules and product steps.
- Moving a product's UI reachability gate into `gatehouse`. It is generic
  to any Ash and LiveView product, and a candidate once a second product
  asks for it.
- A check that a ceiling row was raised by hand. `testing/FR-059/S5` keeps
  raises unchecked; a product that wants that rule keeps its own step.
- A protected-paths step. It is `verification/FR-1003` in
  `grade-what-an-agent-changed`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-999` (bare ids and named test tags are read),
  `verification/FR-1000` (the schema link keeps a product's schemas),
  `verification/FR-1001` (a check that read nothing is not green) and
  `verification/FR-1024` (metadata is read with a YAML parser and written
  one key in place).

## Impact

- `packages/gatehouse_openspec`: `ids.ex`, `scenario_links.ex`, `status.ex`,
  `schemas.ex`, a new `metadata.ex` and a `yaml_elixir` dependency, the
  `openspec:` settings.
- `packages/gatehouse`: `tests/suite_checks.ex`, `doc_rules.ex`, the `tests:`
  and `docs:` settings, the step outcome for an empty input.
- Products: axonn and Reelsberry set none of the new settings and see no
  change, except a check that today passes on an empty input now reports
  `warned`.

## Consumers

- RESHER: turns on `Ids`, `Status`, `ScenarioLinks` and `DocRules`, which it
  keeps off until this lands (its change 151, task 7.6).
  Cost: one rename of its `x-*` metadata keys, and the `key_tags:` and
  `rule_words:` settings in `.gatehouse.exs`.
  Escape hatch: a check stays off with a recorded reason.
- axonn, Reelsberry.
  Cost: none, unless a configured check reads nothing, which now reads `warned`.
  Escape hatch: point the check at a tree it can read, or drop it from the gate.
