## MODIFIED Requirements

### Requirement: `testing/FR-055` — the test kit's public surface is one declared list, each entry with its practice, its doc and an example that runs

The framework's test kit SHALL be one test-only package that a project
outside the umbrella can depend on. The package SHALL declare its public
surface as one list. Each entry SHALL name:
- its module and function, or its tag;
- the practice it serves;
- the hygiene rules it replaces;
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
- **THEN** it holds the data case, the conn case, `with_config/2`, `with_env/1`, the clock's `freeze/1` and `advance/1`, `assert_event/2` and `refute_event/2`, `stub_port/2` and `expect_port/3`, `seed!/3`, the quarantine tag and `start/1`, each with a practice anchor, the hygiene rules it replaces and an example path that exists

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

### Requirement: `testing/FR-058` — every generator writes its test in the kit's forms, and an upgrade never rewrites a test the app owns

Each test a generator writes SHALL:
- use the app's kit case;
- be async;
- seed rows through the kit's seed function;
- test a page without a browser;
- set config, environment, time and ports only through the kit.

Each such test SHALL produce no finding under the hygiene rule set. The
code a generator writes SHALL read time, config, environment and ports
through the runtime readers.

The generated app's guide and the generators' usage rules SHALL name each
testing practice and the kit entry for it.

An upgrade SHALL add the kit's support, dependency, configuration and
start call where they are missing. It SHALL keep loading any script helper
the app still has. It SHALL NOT change a test file.

#### Scenario: each generator's test is clean {#testing/FR-058/S1}
- **WHEN** every generator writes its test into a fixture app
- **THEN** each written test uses the app's case with `async: true`, and the hygiene rule set reports no finding over the app's `test/` tree

#### Scenario: rows are seeded, not created by action {#testing/FR-058/S2}
- **WHEN** the tests the entity, view, list, record-page and operation generators write are read
- **THEN** each row they set up comes from `seed!/3`, and none calls a create action to set up state

#### Scenario: generated code reads time through the reader {#testing/FR-058/S3}
- **WHEN** the code the generators write and `LagrangeApp.Probe` are searched for direct wall-clock reads
- **THEN** none is found, and each reads `LagrangeApp.Clock.now/0`

#### Scenario: the guides name the practices {#testing/FR-058/S4}
- **WHEN** a generated app's `AGENTS.md` and `lagrange_gen`'s usage rules are rendered
- **THEN** each has a "Tests" section naming each practice of `docs/agents/testing-practices.md` with its kit entry, in the same order

#### Scenario: an upgrade leaves the app's tests alone {#testing/FR-058/S5}
- **GIVEN** an app generated before this change, with `test/support/samples.exs`, a hand-edited operation test and a test the person wrote
- **WHEN** `mix lagrange_gen.upgrade` runs and the suite runs
- **THEN** no file under `test/` other than `test_helper.exs` and new `test/support/*.ex` files changed, `samples.exs` still loads, and the suite passes as before
