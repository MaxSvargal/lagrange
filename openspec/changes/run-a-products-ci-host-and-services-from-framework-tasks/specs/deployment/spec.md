## ADDED Requirements

### Requirement: `deployment/FR-519` - the CI include ships the release jobs and the framework seed

`ci/gate.gitlab-ci.yml` SHALL define `.lagrange_release`,
`.lagrange_deploy`, `.lagrange_rollback` and `.lagrange_unprotected`.

- The release, deploy and rollback templates SHALL run only for a
  protected ref, and never for a schedule or a merge request.
- `.lagrange_release` SHALL run `release.sh build "$CI_COMMIT_SHA"`
  and pass the digest it prints to the deploy job as `RELEASE_DIGEST`.
- `.lagrange_deploy` SHALL refuse a framework directory whose checkout
  is not at the revision `mix.lock` pins, or has changes that revision
  does not hold, through `seed-framework.sh --check`. It SHALL then run
  `release.sh activate "$CI_COMMIT_SHA" "$RELEASE_DIGEST"`. It SHALL fail
  when the serving node's `/internal/release` names a commit other than
  `$CI_COMMIT_SHA`.
- `.lagrange_rollback` SHALL be manual and run `release.sh rollback`.
- `.lagrange_unprotected` SHALL fail, saying the deploy did not run,
  for an unprotected ref.
- Each template SHALL call `release.sh` as
  `$LAGRANGE_FRAMEWORK_DIR/packages/lagrange_host/priv/bin/release.sh`.
  `LAGRANGE_FRAMEWORK_DIR` SHALL default to
  `/opt/$LAGRANGE_PRODUCT/build/deps/lagrange`.
- The deploy and rollback templates SHALL run on the
  `$LAGRANGE_PRODUCT-deploy` runner, under one resource group, with no
  `before_script`, so that they compile nothing.

`.lagrange_toolchain` SHALL run
`packages/lagrange_host/priv/bin/seed-framework.sh` from
`$LAGRANGE_FRAMEWORK_DIR` before any Mix command, when that directory
exists. The script SHALL check out `deps/lagrange` at the locked
revision, fetching it from that directory, with the lock's URL as
`origin`, so that `mix deps.get` fetches nothing for it. When the lock
pins no git revision of `lagrange`, the script SHALL do nothing and exit
0. When the source does not hold the locked revision, the script SHALL
exit 1 naming the revision and `mix host.deploy`.

#### Scenario: the seed checks out the locked revision {#deployment/FR-519/S1}
- **GIVEN** a fixture product whose `mix.lock` pins `lagrange` at commit B, and a fixture framework repository holding commits A and B and checked out at A
- **WHEN** `seed-framework.sh <framework repository>` runs in the product
- **THEN** `deps/lagrange` is at B with no changes, and its `origin` URL is the lock's

#### Scenario: a lock with no git pin needs no seed {#deployment/FR-519/S2}
- **GIVEN** a project whose `mix.lock` has no `lagrange` git entry
- **WHEN** `seed-framework.sh <any directory>` runs
- **THEN** it exits 0 and creates no `deps/lagrange`

#### Scenario: a source without the locked revision {#deployment/FR-519/S3}
- **GIVEN** a fixture framework repository that lacks the locked commit
- **WHEN** `seed-framework.sh` runs against it
- **THEN** it exits 1 naming the commit and `mix host.deploy`, and leaves `deps/lagrange` as it was

#### Scenario: the templates call the scripts they shipped with {#deployment/FR-519/S4}
- **WHEN** `ci/gate.gitlab-ci.yml` is parsed as YAML
- **THEN** `.lagrange_release`, `.lagrange_deploy`, `.lagrange_rollback` and `.lagrange_unprotected` exist, every `release.sh` call starts with `$LAGRANGE_FRAMEWORK_DIR/packages/lagrange_host/priv/bin/`, every subcommand they pass is one `release.sh` dispatches on (`packages/lagrange_host/priv/bin/release.sh:559-577`), and the deploy and rollback templates have an empty `before_script`

#### Scenario: the deploy refuses a framework directory off the pin {#deployment/FR-519/S5}
- **GIVEN** the deploy template's script, a fixture product locked at B, and a framework directory at A
- **WHEN** the script runs with a stub `release.sh` on that directory
- **THEN** it exits 1 naming both commits, and the stub records no `activate`

### Requirement: `deployment/FR-520` - a product writes the CI include from its pin

`mix lagrange.ci.include` SHALL write `.gitlab/lagrange.gitlab-ci.yml`.
The file SHALL be the pinned framework's `ci/gate.gitlab-ci.yml` under a
first line that names the task as its writer. With `--check`, the task
SHALL write nothing, and SHALL exit 1 with the diff when the file
differs from what it would write. `mix lagrange.upgrade` SHALL run the
task when the product's include starts with that line. It SHALL add
`{:"ci include", Mix.Tasks.Lagrange.Ci.Include}` to the product's gate
once.

#### Scenario: the include follows the pin {#deployment/FR-520/S1}
- **GIVEN** a fixture product with a generated include written from framework revision A, and a framework at revision B whose `ci/gate.gitlab-ci.yml` differs
- **WHEN** `mix lagrange.ci.include --check` runs against B, then `mix lagrange.ci.include`, then `--check` again
- **THEN** the first check exits 1 with the diff, and the second exits 0

#### Scenario: the upgrade rewrites the include and gates it {#deployment/FR-520/S2}
- **GIVEN** a fixture product with a generated include and no `ci include` gate step
- **WHEN** `mix lagrange.upgrade` runs twice
- **THEN** the include equals the pinned file under the header, and `.gatehouse.exs` names the step once

#### Scenario: a hand-written include is left alone {#deployment/FR-520/S3}
- **GIVEN** a product whose `.gitlab/lagrange.gitlab-ci.yml` does not start with the header
- **WHEN** `mix lagrange.upgrade` runs
- **THEN** the file is unchanged and no gate step is added
