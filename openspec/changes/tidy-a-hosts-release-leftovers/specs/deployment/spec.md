## ADDED Requirements

### Requirement: `deployment/FR-2046` — a good deploy removes the staged copies of sealed releases and the build envs the host does not use

At the end of a successful deploy, `release.sh tidy` SHALL remove each staged `releases/<sha>` whose sealed copy exists in `deployed/`, and each `_build/<env>` of the build tree outside the kept envs, which are `LAGRANGE_BUILD_ENVS` of the product's `product.env` and `prod test` when it is absent. A tidy that fails SHALL NOT change the deploy's result, and no tidy SHALL remove anything under `deployed/`, a build tree's `deps`, or the product's root.

#### Scenario: a sealed release's staged copy is removed {#deployment/FR-2046/S1}
- **GIVEN** `releases/B` and a sealed `deployed/B`, and `releases/D` with no sealed copy
- **WHEN** `release.sh tidy` runs
- **THEN** `releases/B` is gone and `releases/D` remains

#### Scenario: the build tree keeps the envs the host uses {#deployment/FR-2046/S2}
- **GIVEN** a build tree whose `_build` holds `prod`, `test` and `dev`
- **WHEN** `release.sh tidy` runs with no `LAGRANGE_BUILD_ENVS`
- **THEN** `_build/prod` and `_build/test` remain and `_build/dev` is gone

#### Scenario: a product lists its own envs {#deployment/FR-2046/S3}
- **GIVEN** `LAGRANGE_BUILD_ENVS=prod staging` in `product.env` and a `_build` holding `prod`, `test` and `staging`
- **WHEN** `release.sh tidy` runs
- **THEN** `_build/prod` and `_build/staging` remain and `_build/test` is gone

#### Scenario: a failed tidy does not fail the deploy {#deployment/FR-2046/S4}
- **GIVEN** a good cutover and a tidy that exits non-zero
- **WHEN** `deploy.sh` ends
- **THEN** it exits 0 and prints a warning naming the tidy
