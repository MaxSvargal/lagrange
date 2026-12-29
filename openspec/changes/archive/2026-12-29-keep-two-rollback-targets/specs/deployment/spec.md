## ADDED Requirements

### Requirement: `deployment/FR-428` — the host keeps two rollback targets

`release.sh` SHALL keep two rollback targets, `deployed/previous` and `deployed/previous-2`. A cutover to a new release SHALL make the release it replaces `previous` and the former `previous` `previous-2`. `release.sh rollback` SHALL switch to `previous` and then make `previous-2` the new `previous`, so a second rollback reaches the release two deploys back, and SHALL refuse when no target is left. `prune` SHALL NOT remove a release either link names. `lagrange-status` SHALL name both in its `release` item.

#### Scenario: two deploys keep both releases before them {#deployment/FR-428/S1}
- **GIVEN** release A serving
- **WHEN** B and then C are deployed, and `prune` runs keeping no unlinked release
- **THEN** C is current, B is `previous`, A is `previous-2`, and all three remain installed

#### Scenario: two rollbacks reach the release two deploys back {#deployment/FR-428/S2}
- **GIVEN** C serving after A and B
- **WHEN** `release.sh rollback` runs three times
- **THEN** the first serves B with A as `previous`, the second serves A with no `previous`, and the third is refused naming no previous release

## MODIFIED Requirements

### Requirement: `deployment/FR-200` — a deploy says whether its cutover failed

`mix host.deploy` SHALL report the cutover apart from the checks after it. A failed cutover SHALL exit 1. A good cutover whose later check failed SHALL exit 3, name the failing check and tell the operator to deploy at most once more before `mix host.rollback`, because the release before this deploy stays a rollback target, as `previous-2`, through one more deploy and no further (`deployment/FR-428`). Neither SHALL exit 0.

#### Scenario: the cutover fails {#deployment/FR-200/S1}
- **WHEN** `deploy.sh` exits non-zero
- **THEN** the task prints `fail cutover`, raises saying the cutover failed, and exits 1

#### Scenario: a later check fails {#deployment/FR-200/S2}
- **WHEN** `deploy.sh` exits 0 and a status item fails
- **THEN** the task prints `ok cutover` and a warning to deploy at most once more before `mix host.rollback`, exits 3, and no item's next command is `mix host.deploy`

#### Scenario: nothing fails, or nothing was started {#deployment/FR-200/S3}
- **WHEN** every status item passes, or `--no-start` was given and an item fails
- **THEN** the first exits 0 with `ok cutover`, and the second exits 1 with no cutover item and no warning
