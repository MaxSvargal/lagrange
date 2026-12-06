## ADDED Requirements

### Requirement: `deployment/FR-2046` — a host keeps a product's serving release and one previous, and a good deploy tidies the rest

After a cutover `release.sh` SHALL keep the serving release and `previous` under `deployed/`, and `prune` SHALL remove every other deployed release unless `LAGRANGE_KEEP_RELEASES` asks for more. Rollback SHALL switch to `previous` and SHALL refuse when none is left. At the end of a successful deploy, `release.sh tidy` SHALL remove each staged `releases/<sha>` whose sealed copy exists in `deployed/`, and each `_build/<env>` of the build tree not named in `LAGRANGE_BUILD_ENVS` (default `prod`). A tidy that fails SHALL NOT change the deploy's result, and no tidy SHALL remove `deployed/current`, `deployed/previous`, a slot's release, `deps` or the product's root.

#### Scenario: three deploys keep the last two {#deployment/FR-2046/S1}
- **GIVEN** releases A, B and C deployed in turn and pruned keeping no unlinked release
- **THEN** C is current, B is `previous`, and A is not installed

#### Scenario: rollback reaches the previous release once {#deployment/FR-2046/S2}
- **GIVEN** C serving after A and B
- **WHEN** `release.sh rollback` runs twice
- **THEN** the first serves B, and the second is refused naming no previous release

#### Scenario: a sealed release's staged copy is removed {#deployment/FR-2046/S3}
- **GIVEN** `releases/B` and a sealed `deployed/B`, and `releases/D` with no sealed copy
- **WHEN** `release.sh tidy` runs
- **THEN** `releases/B` is gone and `releases/D` remains

#### Scenario: the build tree keeps the envs it builds {#deployment/FR-2046/S4}
- **GIVEN** a build tree whose `_build` holds `prod`, `dev` and `test`
- **WHEN** `release.sh tidy` runs with the default `LAGRANGE_BUILD_ENVS`
- **THEN** `_build/prod` remains and `_build/dev` and `_build/test` are gone

#### Scenario: a failed tidy does not fail the deploy {#deployment/FR-2046/S5}
- **GIVEN** a good cutover and a tidy that exits non-zero
- **WHEN** `deploy.sh` ends
- **THEN** it exits 0 and prints a warning naming the tidy
