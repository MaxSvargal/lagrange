## ADDED Requirements

### Requirement: `testing/FR-1214` - the base resolves with its source

`Gatehouse.Base.resolve/1` SHALL return the base ref and the source that gave
it, in this order: the `--base` flag, the `GATEHOUSE_BASE` environment
variable, the `base:` setting of `.gatehouse.exs`, `main`. No other
environment variable SHALL decide the base.

#### Scenario: the repository beats a stale variable name {#testing/FR-1214/S1}
- **GIVEN** `.gatehouse.exs` with `base: "main"` and the variable `RESHER_BASE_REF=develop`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `main` from `.gatehouse.exs`

#### Scenario: an explicit override wins {#testing/FR-1214/S2}
- **GIVEN** `GATEHOUSE_BASE=release` and `base: "main"`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `release` from the environment

### Requirement: `testing/FR-1215` - a diff gate names its base source

A diff check SHALL print `base: REF (from SOURCE)` once per run, SHALL record
the same in its verdict, and SHALL warn when `GATEHOUSE_BASE` is set and
differs from the setting of `.gatehouse.exs`.

#### Scenario: the source is printed {#testing/FR-1215/S1}
- **GIVEN** `.gatehouse.exs` with `base: "main"`
- **WHEN** `mix precommit` runs
- **THEN** its output holds `base: main (from .gatehouse.exs)`

#### Scenario: a differing override warns {#testing/FR-1215/S2}
- **GIVEN** `GATEHOUSE_BASE=develop` and `base: "main"`
- **WHEN** `mix precommit` runs
- **THEN** a warning names both values

### Requirement: `testing/FR-1216` - hooks read the base from one command

`mix gatehouse.base` SHALL print the resolved ref and its source, and the
plugin's hook scripts SHALL use it where they need a base.

#### Scenario: the command prints the pair {#testing/FR-1216/S1}
- **GIVEN** `base: "main"` in `.gatehouse.exs`
- **WHEN** `mix gatehouse.base` runs
- **THEN** it prints `main` and `.gatehouse.exs`
