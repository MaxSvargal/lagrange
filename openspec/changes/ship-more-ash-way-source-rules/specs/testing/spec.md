## ADDED Requirements

Reason (`testing/FR-026`): four bypass patterns recur in products, and each product copies the rule that finds them.

### Requirement: `testing/FR-1273` — four opt-in rules find the patterns that skip a product's own standard

`Gatehouse.SourceRules.AshWay` SHALL provide `skip_authorization` (an `authorize?: false` option), `hand_workers` (a `use Oban.Worker`), `hand_topics` (a PubSub broadcast or subscribe, or a topic literal with the configured prefix, outside `topic_files:`) and `lib_wall_clock` (a direct wall-clock read outside `clock_files:`). Each SHALL be a rule that only the files in its seams row may match, SHALL report a listed file that no longer matches, and SHALL read code, not prose or strings.

#### Scenario: a new bypass is refused {#testing/FR-1273/S1}
- **GIVEN** `ash_way: [rules: ["skip_authorization", "hand_workers"]]` and a diff that adds `Ash.read!(q, authorize?: false)` to one file and `use Oban.Worker` to another, neither listed in the seams
- **WHEN** the `source_rules` step runs
- **THEN** it fails naming both files, each with its rule and the seams file

#### Scenario: the owner file is not a deviation {#testing/FR-1273/S2}
- **GIVEN** `topic_files: ["lib/shop/topic.ex"]`, `clock_files: ["lib/shop/clock.ex"]`, a `Phoenix.PubSub.broadcast` in the first and a `DateTime.utc_now()` in the second
- **WHEN** the `source_rules` step runs
- **THEN** neither is reported and neither needs a seam

#### Scenario: a mention in prose or a string is not a hit {#testing/FR-1273/S3}
- **GIVEN** `authorize?: false` and `use Oban.Worker` in a moduledoc and a string, and `DateTime.utc_now()` in a comment
- **WHEN** the `source_rules` step runs
- **THEN** it reports nothing

#### Scenario: a stale seam is reported {#testing/FR-1273/S4}
- **GIVEN** a seams row for `hand_workers` that lists a file with no `use Oban.Worker`
- **WHEN** the `source_rules` step runs
- **THEN** it reports that file and says to drop it

### Requirement: `testing/FR-1274` — a rule fires only in a project that names it

`AshWay.rules/1` SHALL build `skip_authorization`, `hand_workers`, `hand_topics` and `lib_wall_clock` only when `ash_way: [rules:]` names them. A project with no such setting SHALL get the two rules it gets today.

#### Scenario: an unnamed rule is absent {#testing/FR-1274/S1}
- **GIVEN** `AshWay.rules/1` over a config with no `ash_way:` section
- **WHEN** the rule names are listed
- **THEN** they are `raw_ecto` and `read_then_filter` only

#### Scenario: a named rule is present {#testing/FR-1274/S2}
- **GIVEN** a config with `ash_way: [rules: ["lib_wall_clock"]]`
- **WHEN** the rule names are listed
- **THEN** they hold `lib_wall_clock` and the two existing rules, and not `hand_topics`
