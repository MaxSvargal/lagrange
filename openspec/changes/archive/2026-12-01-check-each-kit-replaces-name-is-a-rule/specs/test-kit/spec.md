## ADDED Requirements

### Requirement: `testing/FR-1537` - every name a surface row replaces is a hygiene rule

The `package_surface` step SHALL fail on a name in a surface row's
`replaces:` that is not the name of a rule of the configured hygiene rule
set, naming the entry and the name.

#### Scenario: a replaced name that is no rule fails {#testing/FR-1537/S1}
- **GIVEN** a rule set with the rule `sleep`, and a surface row whose `replaces:` holds `:sleep` and `:naps`
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the row's entry and `naps`, and passes once `:naps` is removed

## MODIFIED Requirements

### Requirement: `testing/FR-055` — the test kit's public surface is one declared list, each entry with its practice, its doc and an example that runs

The framework's test kit SHALL be one test-only package that a project
outside the umbrella can depend on. The package SHALL declare its public
surface as one list. Each entry SHALL name:
- its module and function, or its tag;
- the practice it serves;
- the hygiene rules it replaces, none when no hygiene rule covers its practice;
- its example test.

Each entry SHALL have a doc and an example test. The examples SHALL run
async in the package's own suite, from the package alone, and SHALL name
no product module.

The `package_surface` step SHALL fail on:
- an entry without a doc or an example;
- a hygiene rule whose replacement names no entry;
- a line a diff adds to a product test that calls a kit module that is not
  on the surface.

#### Scenario: the surface lists each entry with its practice and example {#testing/FR-055/S1}
- **WHEN** the kit's surface is listed
- **THEN** it holds the data case, the conn case, `with_config/2`, `with_env/1`, the clock's `freeze/1` and `advance/1`, `assert_event/2` and `refute_event/2`, `stub_port/2` and `expect_port/3`, `seed!/2`, the quarantine tag and `start/1`, each with a practice anchor, the hygiene rules it replaces (none when no rule covers its practice) and an example path that exists

#### Scenario: an undocumented entry fails {#testing/FR-055/S2}
- **GIVEN** a surface entry whose function has no doc, and another whose example file is missing
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming both entries and what each lacks

#### Scenario: every hygiene rule points at the kit {#testing/FR-055/S3}
- **GIVEN** a hygiene rule whose replacement names a function not on the surface
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the rule and the function

#### Scenario: the examples run alone and async {#testing/FR-055/S4}
- **WHEN** the kit package's suite runs from its own directory
- **THEN** every example passes, every example module is `async: true`, and no example's closure holds a file under `apps/` or `packages/`

#### Scenario: an off-surface kit call in a product test is reported {#testing/FR-055/S5}
- **GIVEN** a diff that adds a call to an internal kit module to a test under `apps/axonn/test`
- **WHEN** the `package_surface` step runs
- **THEN** it fails naming the file, the line and the surface entry to use
