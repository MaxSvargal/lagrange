## ADDED Requirements

### Requirement: `gates/FR-1992` - every landing route runs the static steps on its merged tree

`mix gatehouse.hotfix.land` (with `--skip-tests` too), `mix lagrange.ship` and
the loop lander SHALL run the static steps on the merged tree before they push:
every tracked `.ex` and `.exs` file parses, then the gate's `compile`, `format`
and `credo` steps as the project defines them. A red SHALL land nothing and
name every red. `--skip-tests` SHALL skip tests only.

#### Scenario: a hotfix that leaves an unparseable file {#gates/FR-1992/S1}
- **GIVEN** a hotfix branch that adds a test fixture which does not parse
- **WHEN** `mix gatehouse.hotfix.land --skip-tests` runs
- **THEN** it exits 16 with `static: red on the merged tree` naming the file, and the remote main is unchanged

#### Scenario: the loop lander refuses an unparseable file {#gates/FR-1992/S2}
- **GIVEN** a loop branch that adds a fixture which does not parse
- **WHEN** the loop lands it
- **THEN** the landing fails at the gate with a `static` finding and main stays

#### Scenario: the ship queue keeps a red branch and lands the next {#gates/FR-1992/S3}
- **GIVEN** a lane branch that adds a file which does not parse, then a green lane branch
- **WHEN** `mix lagrange.ship` ships both
- **THEN** the first stays red naming the file and line, and the second lands

### Requirement: `gates/FR-1993` - precommit refuses an unparseable tracked Elixir file

The precommit `format` step SHALL refuse when any tracked `.ex` or `.exs` file
does not parse, tests and fixtures no compile reaches included, naming every
such file with its line.

#### Scenario: a fixture no compile reaches {#gates/FR-1993/S1}
- **GIVEN** a tracked `test/fixtures/never_compiled.exs` holding `for ... <- items, do: %{}` as a bare argument
- **WHEN** the tracked files are judged
- **THEN** that file is named with its line, and an untracked draft is not

#### Scenario: the format step refuses {#gates/FR-1993/S2}
- **GIVEN** the same tree
- **WHEN** the precommit `format` step runs
- **THEN** it fails naming the fixture
