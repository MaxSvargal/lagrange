## ADDED Requirements

### Requirement: `deployment/FR-517` - a product's release takes its commit and seeds steps from the kernel

`Lagrange.Platform.Release.Steps.write_commit/1` SHALL write the
release's `COMMIT` file. The value SHALL be `LAGRANGE_RELEASE_COMMIT`
when it is set and non-empty, else `git rev-parse HEAD` in the project
root, else `unknown`. `Lagrange.Platform.Release.Steps.strip_seeds/1`
SHALL remove every `lib/*/priv/repo/seeds.exs` from the release and
nothing else. The product starter's `mix.exs` SHALL declare a release of
the product's applications with `steps: [:assemble,
&Lagrange.Platform.Release.Steps.strip_seeds/1,
&Lagrange.Platform.Release.Steps.write_commit/1]`. When `lagrange_kernel.install`
runs on a project whose release lacks either step, it SHALL print a
notice naming the step and SHALL NOT rewrite the release.

#### Scenario: the variable wins over the checkout {#deployment/FR-517/S1}
- **GIVEN** a fixture product in a git checkout at commit A, built with `LAGRANGE_RELEASE_COMMIT` set to B
- **WHEN** `mix release` runs
- **THEN** the release's `COMMIT` holds B, and `Lagrange.Platform.Release.commit/1` reads B

#### Scenario: the checkout names the commit when the variable is unset {#deployment/FR-517/S2}
- **GIVEN** the fixture of S1 with the variable unset
- **WHEN** `mix release` runs
- **THEN** `COMMIT` holds A

#### Scenario: no source gives unknown {#deployment/FR-517/S3}
- **GIVEN** the fixture copied out of git with the variable unset
- **WHEN** `mix release` runs
- **THEN** `COMMIT` holds `unknown`, and the release still assembles

#### Scenario: only the seeds leave the release {#deployment/FR-517/S4}
- **GIVEN** a fixture product whose app has `priv/repo/seeds.exs` and `priv/repo/migrations`
- **WHEN** `mix release` runs with the two steps
- **THEN** the release holds no `seeds.exs` and holds every migration

#### Scenario: a starter product passes the host's commit check {#deployment/FR-517/S5}
- **GIVEN** a product written by `mix lagrange_kernel.install` and committed
- **WHEN** `packages/lagrange_host/priv/bin/release.sh`'s build runs on that commit
- **THEN** it does not stop with "the release names ..., not ..."
