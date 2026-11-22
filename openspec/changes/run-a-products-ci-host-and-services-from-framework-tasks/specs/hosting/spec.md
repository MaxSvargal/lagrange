## ADDED Requirements

### Requirement: `hosting/FR-010` - hosting ships the sandbox image recipe

`Lagrange.Hosting.FullstackImage` SHALL build the image from the
product's `docker/Dockerfile.sandbox-fullstack` when it exists, and
otherwise from `priv/sandbox/Dockerfile` in `lagrange_hosting`. It SHALL
use the product's `docker/sandbox-prewarm/` as the prewarm project when
that directory exists. `dockerfile:` and `prewarm:` under
`config :lagrange_hosting, Lagrange.Hosting.FullstackImage` SHALL name
other paths, relative to the product root. The package's Dockerfile
SHALL take the prewarm project from a named build context. When no
prewarm project exists, it SHALL build an image with no prewarm layer.
The image tag SHALL digest the Dockerfile and prewarm files actually
used, and `dockerfile/0` SHALL return that Dockerfile's path.

#### Scenario: a product with no recipe gets the package's {#hosting/FR-010/S1}
- **GIVEN** a fixture product with no `docker/` directory
- **WHEN** `FullstackImage.bake_inputs/0` and the build command are read with a recording runner
- **THEN** the Dockerfile is the package's `priv/sandbox/Dockerfile`, no prewarm file is an input, and the command passes an empty prewarm context

#### Scenario: the product's files win {#hosting/FR-010/S2}
- **GIVEN** a fixture product with `docker/Dockerfile.sandbox-fullstack` and `docker/sandbox-prewarm/{mix.exs,mix.lock}`
- **WHEN** the bake inputs are read
- **THEN** they are those three files, in that order, as they are today

#### Scenario: the tag follows the files used {#hosting/FR-010/S3}
- **GIVEN** the package's Dockerfile and a configured `prewarm:` directory
- **WHEN** one byte of that directory's `mix.lock` changes and the module is recompiled
- **THEN** `image/0` names a different tag

#### Scenario: the package's image runs a generated app {#hosting/FR-010/S4}
- **GIVEN** a Docker daemon and the package's Dockerfile with no prewarm project
- **WHEN** the image is built and a sandbox starts a fresh app from the generator's base template in it
- **THEN** the app answers on `service_port/0`, and its files are owned by the uid `Lagrange.Hosting.ImageUser` expects

### Requirement: `hosting/FR-011` - hosting ships the Caddy routing rig

`mix lagrange_hosting.routing [PATHS]` SHALL run the `:integration_caddy`
tests at `PATHS` against a real Caddy, reached over its admin socket, and
a tmpfs PostgreSQL. It SHALL use the images `services.env` pins and the
compose file `priv/routing/compose.yml` in `lagrange_hosting`. With no
`PATHS`, run from `lagrange_hosting`, it SHALL run the package's routing
tests. Run from a product, it SHALL build the product's tree into the
test image and seed `deps/lagrange` there from the lock with
`seed-framework.sh` (`deployment/FR-519`). The framework source SHALL be
the framework checkout's common git directory, which the task resolves
and passes as a named build context, so the product names no framework
path for the rig. It SHALL
take the stack down after the run, pass or fail, and exit with the
tests' status. `ops/tiers.exs` SHALL name the task, run by the loop
host's nightly proof (`deployment/FR-522`), as where the tier runs.

#### Scenario: the package's routing tests run in the rig {#hosting/FR-011/S1}
- **GIVEN** a Docker daemon
- **WHEN** `mix lagrange_hosting.routing` runs in `packages/lagrange_hosting`
- **THEN** `Lagrange.Hosting.Routing.AdminApiUnreachableTest` and `CaddyUnchangedWriteTest` run and are not skipped, and the run exits 0

#### Scenario: the stack comes down after a failure {#hosting/FR-011/S2}
- **GIVEN** a Docker daemon and a fixture routing test that fails
- **WHEN** the task runs it
- **THEN** it exits non-zero, and `docker compose ls` lists no project of the rig

#### Scenario: a framework worktree as the source {#hosting/FR-011/S3}
- **GIVEN** a fixture product run with `LAGRANGE_PATH` naming a git worktree of a fixture framework, whose `.git` is a file
- **WHEN** the task's compose command is read with a recording runner
- **THEN** the `framework` context is the framework's common git directory, and neither `priv/routing/compose.yml` nor `priv/routing/Dockerfile` names a path under `deps/lagrange`
