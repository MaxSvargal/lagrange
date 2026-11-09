## MODIFIED Requirements

### Requirement: `verification/FR-019` — property runs follow one profile, and a failure prints a ready example

A property with no `max_runs:` of its own SHALL run the profile's count,
set by the product's `config :stream_data, max_runs:`: low for every push
gate, high on the nightly lane (`mix test.properties`). A `max_runs:`
literal with no comment on its line or the line above SHALL count against
a ceiling, and a count beyond it SHALL fail
`lagrange.engine.lint.max_runs`. A failing derived property SHALL print
the seed, the command that replays it and the shrunk draw as an `example`
block ready to paste into the companion.

#### Scenario: a new bare literal is counted {#verification/FR-019/S1}
- **WHEN** a test source holds one `max_runs:` literal with no comment and one under a reason comment
- **THEN** the lint counts only the first

#### Scenario: a printed example fails the same way {#verification/FR-019/S2}
- **WHEN** a derived property fails and its printed example is pasted into a companion
- **THEN** the companion compiles and that example fails with the same outcome

## ADDED Requirements

### Requirement: `verification/FR-1075` - the examples lints run in any product

`lagrange_engine` SHALL ship `lagrange.engine.lint.examples`,
`lagrange.engine.lint.tautology` and `lagrange.engine.lint.max_runs`, and
`lagrange_test_kit` SHALL ship `lagrange_test_kit.untested_actions`. Each
SHALL read the apps of the Mix project it runs in, their `ash_domains`,
and each app's `lib/` and `test/`, and SHALL take a ceiling only from a
`--ceiling <path>` flag. With no ceiling a task SHALL print its count and
pass. No task's code SHALL name a product.

#### Scenario: a project with no axonn paths {#verification/FR-1075/S1}
- **GIVEN** a fixture umbrella with the app `shop`, one domain with a write action no test calls, and no ceiling flag
- **WHEN** `lagrange_test_kit.untested_actions` runs
- **THEN** it prints a count of one naming the domain, the function and the action, and passes

#### Scenario: a ceiling flag holds the count {#verification/FR-1075/S2}
- **GIVEN** the same fixture and a ceiling file holding `0`
- **WHEN** the task runs with `--ceiling` naming that file
- **THEN** it fails naming the count and the file

#### Scenario: the tautology lint finds the product's companions {#verification/FR-1075/S3}
- **GIVEN** a fixture app with an `ensures` check that calls the action it checks, in a companion under `apps/shop/test/`
- **WHEN** `lagrange.engine.lint.tautology` runs with no flags
- **THEN** it fails naming that check
