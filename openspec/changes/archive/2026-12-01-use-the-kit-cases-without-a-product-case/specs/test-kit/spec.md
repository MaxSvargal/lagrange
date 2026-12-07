## ADDED Requirements

### Requirement: `testing/FR-1619` - a test uses the kit cases directly, configured in `config/test.exs`

`use LagrangeTestKit.DataCase` and `use LagrangeTestKit.ConnCase` SHALL read the case options `repo:`, `endpoint:`, `keep_tables:`, `prepare:`, `bind:`, `context:`, `scope:`, `imports:`, `import:` (modules each test module imports) and `use:` (modules or `{module, argument}` pairs each test module uses) from `config :lagrange_test_kit, LagrangeTestKit.DataCase` and, for the conn case, from that key and `config :lagrange_test_kit, LagrangeTestKit.ConnCase`, with `Application.compile_env/3`. An option given to `use` SHALL win over the same config key. A config key the case does not know SHALL fail the compile with an error naming the key and the known keys. A product SHALL NOT need a case module of its own; one that keeps it SHALL behave as before.

#### Scenario: a test module on the kit case with config only {#testing/FR-1619/S1}
- **GIVEN** a fixture app whose `config/test.exs` names `repo:`, `keep_tables:` and `import: [Ecto.Query]` under `LagrangeTestKit.DataCase`, and a test module that says only `use LagrangeTestKit.DataCase`
- **WHEN** the test writes a row and calls `from/2`
- **THEN** the row is in the test's sandbox and gone after it, `from/2` compiles without a qualified call, and no case module of the app exists

#### Scenario: a `use` option wins over the config {#testing/FR-1619/S2}
- **GIVEN** the config of S1 and a second test module with `use LagrangeTestKit.DataCase, repo: nil`
- **WHEN** both run
- **THEN** the second opens only the owner record and takes no sandbox, and the first is unchanged

#### Scenario: an unknown key fails the compile {#testing/FR-1619/S3}
- **GIVEN** a config naming `repos:` under `LagrangeTestKit.ConnCase`
- **WHEN** a test module using the conn case compiles
- **THEN** it fails with an error naming `repos:` and the known keys

### Requirement: `testing/FR-1620` - one `LagrangeTestKit.start()` does the generic setup

`LagrangeTestKit.start/0` SHALL call `start/1` with the options of `config :lagrange_test_kit, LagrangeTestKit`. `start/1` SHALL, before anything runs git, remove `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_COMMON_DIR` and `GIT_PREFIX` from the test VM's environment. It SHALL set ExUnit's `max_cases` to the first repo's `pool_size` when the command line gives no `--max-cases`. It SHALL start the shares of `test/shares.exs` when that file exists and `shares:` is not given. It SHALL make the Mox mock of every port of `config :lagrange_test_kit, ports:` before the first test runs. Every step `start/1` does today SHALL stay.

#### Scenario: a one-line helper {#testing/FR-1620/S1}
- **GIVEN** a fixture app whose `test/test_helper.exs` holds only `LagrangeTestKit.start()`, with `repos:`, `exunit: [exclude: [:browser]]` and `ports: [mailer: Fixture.Mailer]` in its config, and `GIT_DIR` set in the shell that runs `mix test`
- **WHEN** a test reads `System.get_env("GIT_DIR")`, `ExUnit.configuration()` and the mock of `:mailer`
- **THEN** `GIT_DIR` is unset, `:browser` is excluded, `max_cases` equals the repo's `pool_size`, and the mock exists before the test's first `expect_port/3`

#### Scenario: the command line wins over the pool size {#testing/FR-1620/S2}
- **GIVEN** the helper of S1
- **WHEN** `mix test --max-cases 1` runs
- **THEN** `max_cases` is 1

#### Scenario: no config, no change {#testing/FR-1620/S3}
- **GIVEN** a helper that calls `LagrangeTestKit.start(repos: [Fixture.Repo])` and no `config :lagrange_test_kit, LagrangeTestKit`
- **WHEN** the suite starts
- **THEN** its ExUnit options equal those of `start/1` before this change, except `max_cases` and the removed `GIT_*` variables

### Requirement: `testing/FR-1621` - derived suites run under plain `mix test` with no product file

When `config :lagrange_test_kit, LagrangeTestKit` does not say `derived: false`, `LagrangeTestKit.start/0` SHALL define, before ExUnit runs, one test module per domain of the product's `ash_domains` config that runs the derived suites of `verification/FR-1233` to `verification/FR-1239` and `testing/FR-1264` over that domain, with the product module that `config :lagrange_test_kit, product:` names or, without it, the platform default of `verification/FR-1233`. A domain whose derived subject keys a compiled test module already holds SHALL NOT get the mounted module. The mounted modules SHALL run in the same gate tiers and budget as the suites they mount (`verification/FR-1239`).

#### Scenario: a domain and no test file {#testing/FR-1621/S1}
- **GIVEN** a fixture app with one domain of one resource with a policy and a constraint, the one-line helper of `testing/FR-1620`, and no test file
- **WHEN** `mix test` runs
- **THEN** the run reports the derived examples of that resource, among them its constraint refusal and its access cells, and fails when the policy is removed

#### Scenario: a hand file is not run twice {#testing/FR-1621/S2}
- **GIVEN** the app of S1 with a test module that `use`s `Lagrange.Examples.Domain` over the same domain
- **WHEN** `mix test` runs
- **THEN** each derived subject key runs once, in the hand module

#### Scenario: turned off {#testing/FR-1621/S3}
- **GIVEN** the app of S1 with `derived: false`
- **WHEN** `mix test` runs
- **THEN** no derived example runs

### Requirement: `testing/FR-1622` - generic test code is folded into the kit by a counted rule

`mix lagrange_test_kit.fold` SHALL list, for a product, each helper that is a fold candidate: a function under `test/support` that two or more test files call, a body that two or more test files repeat (its AST equal with names and literals blanked), or a helper whose body a derived suite or a kit function already gives. Each row SHALL name the helper, the files and, when one exists, the kit function or derived suite with the same body. A move of a candidate into a kit SHALL be counted by `verification/FR-1401`, so an assertion line it moves is not a removed one. The kit's usage rules SHALL state the rule with `(check: mix lagrange_test_kit.fold)`.

#### Scenario: a helper two files call {#testing/FR-1622/S1}
- **GIVEN** a fixture product whose `test/support/helpers.ex` defines `sign_up/1`, called from two test files, and `once/0`, called from one
- **WHEN** `mix lagrange_test_kit.fold` runs
- **THEN** it lists `sign_up/1` with both files and does not list `once/0`

#### Scenario: a helper the kit already has {#testing/FR-1622/S2}
- **GIVEN** a test support function whose body equals `LagrangeTestKit.DataCase.errors_on/1` up to names
- **WHEN** the task runs
- **THEN** its row names `LagrangeTestKit.DataCase.errors_on/1`

### Requirement: `testing/FR-1623` - a test migration lands only when it is measured no worse

`mix gatehouse.migration_report --base REF` SHALL report, for the test files a diff changes, adds or removes, per file and in total, on the base tree and on the tip tree: lines, tests, assertion lines, seconds on the check host, failed runs out of three, and surviving mutants of each module the files cover where the platform's `mutation:` config mutates it. It SHALL take each number from an existing Gatehouse source: lines from git, assertion lines from `Gatehouse.SourceRules.TestIntegrity` with its kit counting (`verification/FR-1401`), tests and seconds from the durations store the recorder writes (the median of three runs per tree), failed runs from `mix gatehouse.flake --repeat 3`, mutants from `mix gatehouse.mutate`. It SHALL exit 1 naming each file whose tip median is more than 5 percent above its base median, that failed in any run, or that lets more mutants survive than on the base, and it SHALL write the table to `migration.report`. A change whose `.openspec.yaml` says `migration: tests` SHALL NOT land unless its last commit names, in a `Migration-Report:` trailer, the hash of a green report of its tip tree.

#### Scenario: a slower file fails the report {#testing/FR-1623/S1}
- **GIVEN** a fixture repository whose tip rewrites one test file with a 200 ms sleep added to a 1 s file
- **WHEN** the report runs against the base
- **THEN** it exits 1, names the file as slower with both medians, and the total row holds both trees' lines, tests and assertion lines

#### Scenario: a flaky or weaker file fails the report {#testing/FR-1623/S2}
- **GIVEN** a tip whose moved test fails in one of three runs, and another whose moved test drops the assertion that kills one mutant
- **WHEN** the report runs for each
- **THEN** the first exits 1 naming one failed run of three, and the second exits 1 naming one more surviving mutant

#### Scenario: a migration change without a green report does not land {#testing/FR-1623/S3}
- **GIVEN** a change with `migration: tests` whose last commit has no `Migration-Report:` trailer, and one whose trailer names a green report of its tip tree
- **WHEN** the land train forms
- **THEN** the first is held naming the missing report and the second lands
