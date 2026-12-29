## ADDED Requirements

### Requirement: `testing/FR-1556` - every precommit step takes its base from one setting

Every step of `mix precommit` that compares against a base SHALL read it from `Gatehouse.Base.ref/1`: `--base`, else `GATEHOUSE_BASE`, else the `base:` setting of `.gatehouse.exs`, else the origin default branch (`origin/HEAD`, else `origin/main`), and the local `main` only when the repository has no mirror ref. A step SHALL NOT read the local `main` while a mirror ref of the same name exists. A step that prints its base SHALL print the ref and its source. A precommit whose `GATEHOUSE_BASE` and a product's base variable differ SHALL end before the first step, naming both.

#### Scenario: a stale local main {#testing/FR-1556/S1}
- **GIVEN** a fixture checkout whose local `main` is A and whose `origin/main` is B, a descendant of A, and no `--base`, `GATEHOUSE_BASE` or `base:` setting
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `{"origin/main", :default}`

#### Scenario: no remote {#testing/FR-1556/S2}
- **GIVEN** a fixture repository with a local `main` and no remote
- **WHEN** any base-reading step runs with no setting
- **THEN** it takes the local `main`, as before

#### Scenario: GATEHOUSE_BASE wins {#testing/FR-1556/S3}
- **GIVEN** the checkout of S1 and `GATEHOUSE_BASE=origin/release`
- **WHEN** `Gatehouse.Base.resolve/1` runs
- **THEN** it returns `{"origin/release", :env}`

#### Scenario: two bases in one run {#testing/FR-1556/S4}
- **GIVEN** the checkout of S1, `GATEHOUSE_BASE=origin/main` and a product variable naming `main`
- **WHEN** `mix precommit` starts
- **THEN** it ends before the first step, names both refs, and exits non-zero

#### Scenario: the migrations check reads the one base {#testing/FR-1556/S5}
- **GIVEN** the checkout of S1 with a migration added between A and B
- **WHEN** `mix lagrange.migrations.check` runs with no `--base` and no `GATEHOUSE_BASE`
- **THEN** it takes B as the base, does not list that migration as added, and prints `base origin/main (default)`
