## Why

A product's pipeline, its push hook, its Docker sandbox image and its
Caddy routing rig each name the framework checkout by path or copy a
framework file. Lagrange ships each of these pieces in part, so every
product rewrites the remainder. Read on 2026-11-21 (Axonn 3c750c545;
Reelsberry 9cc7d9279 ships none of these files and so gets none of
them):

| Piece | Where | What it costs |
|---|---|---|
| Trunk push to any remote | `packages/gatehouse/priv/githooks/pre-push:10-19`, `axonn@3c750c545:.githooks/pre-push:10-14` | a push of `main` to a CI-only mirror is a trunk push, so it needs a prepush pass (gatehouse) or runs a 13-minute prepush in the hook (Axonn's fork) |
| Release jobs | `axonn@3c750c545:.gitlab-ci.yml:34`, `axonn@3c750c545:.gitlab-ci.yml:167-237` | build, deploy, rollback and the unprotected-ref notice are copied, and each one calls `release.sh` by a path inside the dependency |
| Framework seed | `axonn@3c750c545:.gitlab-ci.yml:36-47`, `axonn@3c750c545:ops/ci/lagrange-pin.sh:1-68` | a CI job cannot fetch the private framework origin, so the product carries a 68-line script that seeds `deps/lagrange` from the build checkout at the locked revision |
| Toolchain and catches | `axonn@3c750c545:.gitlab-ci.yml:36-47`, `axonn@3c750c545:.gitlab-ci.yml:76-83` | copies of `.lagrange_toolchain` and `.lagrange_catches` (`ci/gate.gitlab-ci.yml:9-28`), because the include cannot be reached |
| Sandbox image recipe | `packages/lagrange_hosting/lib/lagrange/hosting/fullstack_image.ex:42-53` | hosting reads `docker/Dockerfile.sandbox-fullstack` and `docker/sandbox-prewarm/` from the product, so Axonn carries a 178-line Dockerfile that only hosting reads |
| Caddy routing rig | `ops/tiers.exs:100-111`, `axonn@3c750c545:docker/compose.routing.yml:1-160`, `axonn@3c750c545:docker/Dockerfile.routing:36-42`, `axonn@3c750c545:docker/Dockerfile.routing:76`, `axonn@3c750c545:docker/run-routing-tests.sh:1-27` | hosting's own `:integration_caddy` tests run only in "a product's routing lane", and Axonn's is the only one, so 296 product lines are the only place two framework test modules run |

Details:

- **The include cannot be reached.** `ci/gate.gitlab-ci.yml:1-6` says a
  product includes it with `include: project:`. The framework's origin
  is a private GitHub repository (`axonn@3c750c545:mix.lock:67`), and the
  product's GitLab runs on its production host, where no Lagrange project
  exists. GitHub CI has been blocked by billing since 2026-09-14, so that
  GitLab is the only CI.
- **The seed already exists twice.** `deploy.sh` seeds the build
  checkout's `deps/lagrange` from a bundle at the locked revision
  (`packages/lagrange_host/priv/bin/deploy.sh:103-116`). Axonn's CI jobs
  seed their own checkout again from that build checkout through
  `lagrange-pin.sh seed`.
- **The deploy job compiles nothing.** `axonn@3c750c545:.gitlab-ci.yml:186-202`
  runs `release.sh activate` from the build checkout's framework
  directory with `before_script: []`, so no Mix task can wrap it.
- **The prewarm set is the product's, the Dockerfile is not.** Axonn's
  `docker/sandbox-prewarm/mix.exs` is the union of the dependencies its
  scaffold emits, and it is embedded into each generated app's lock. The
  Dockerfile is a generic Elixir, Node and procps image with a fixed uid
  (`axonn@3c750c545:docker/Dockerfile.sandbox-fullstack:69-70`) and a
  `COPY` of the prewarm project
  (`axonn@3c750c545:docker/Dockerfile.sandbox-fullstack:142`).
- **The routing rig mounts `deps/lagrange/.git`** only so that
  `lagrange-pin.sh seed` can run inside the image
  (`axonn@3c750c545:docker/compose.routing.yml:117`).

## What Changes

- **A trunk push is a push to the trunk's own remote** (`gates/FR-070`).
  The push hook treats a ref as trunk only when the remote is one of
  `githooks.push.trunk_remotes`. The default is the remote the base
  branch tracks, and `origin` when it tracks none. A push of `main` to a
  mirror runs the branch task. This follows
  `install-git-hooks-from-gatehouse-only`, which is approved, and changes
  none of its requirements.
- **The CI include ships the release jobs and the seed**
  (`deployment/FR-519`).
  - `ci/gate.gitlab-ci.yml` gains `.lagrange_release`,
    `.lagrange_deploy`, `.lagrange_rollback` and `.lagrange_unprotected`.
    They hold the rules, runner tags, resource group and scripts of
    Axonn's four jobs, and call `release.sh` through
    `$LAGRANGE_FRAMEWORK_DIR`.
  - `.lagrange_toolchain` seeds `deps/lagrange` at the locked revision
    from `$LAGRANGE_FRAMEWORK_DIR` before `mix deps.get`, through a new
    `packages/lagrange_host/priv/bin/seed-framework.sh`.
  - The deploy job refuses a framework directory whose checkout is not
    at the locked revision.
  - What each job runs is unchanged: the same `release.sh` subcommands
    with the same arguments.
- **A product writes the include from its pin** (`deployment/FR-520`).
  `mix lagrange.ci.include` writes `.gitlab/lagrange.gitlab-ci.yml` from
  the pinned `ci/gate.gitlab-ci.yml`, under a generated header. `--check`
  is a gate step. `mix lagrange.upgrade` rewrites the file, as it does
  the host playbook. A product's CI becomes an `include: local:` line, a
  variables block and jobs that extend the templates.
- **Hosting ships the sandbox image recipe** (`hosting/FR-010`).
  `packages/lagrange_hosting/priv/sandbox/Dockerfile` is the default. The
  product's `docker/Dockerfile.sandbox-fullstack` and
  `docker/sandbox-prewarm/` still win when they exist, and
  `config :lagrange_hosting, Lagrange.Hosting.FullstackImage, dockerfile:, prewarm:`
  names other paths. With no prewarm project, the image has no prewarm
  layer. The tag digests whichever files are used.
- **Hosting ships the Caddy routing rig** (`hosting/FR-011`).
  `mix lagrange_hosting.routing [PATHS]` runs the `:integration_caddy`
  tests of the package, or of the product it is run from, against a real
  Caddy and a tmpfs Postgres, and then takes the stack down. The image
  seeds the framework from the lock with `seed-framework.sh`. The task
  finds the framework's git directory itself, so the product names no
  framework path and needs no `LAGRANGE_GIT_DIR`.
- **The nightly proof runs the rig** (`deployment/FR-522`). A
  `--nightly` run of `lagrange-prepush` runs it after `mix test.tiers`,
  in a product that has the task or in the framework's own package. A
  seat without Docker notes `routing: no docker` and keeps the verdict.

## Covered elsewhere

Each of these pieces from the same audit already has an open change.
This change only names them:

- CI runner role and the runner's `LAGRANGE_DB_*` env:
  `let-extensions-extend-the-host` (`deployment/FR-280`, its SCR-001).
- Dev services compose and `mix lagrange.services.up`: the same change
  (`deployment/FR-282`).
- The release env template and the generated env example: the same
  change (`deployment/FR-279`, `deployment/FR-283`).
- `ansible.cfg`'s `roles_path`: the same change. Its design records that
  the host tasks already set `ANSIBLE_ROLES_PATH`.
- Molecule seeding of the framework for a push deploy:
  `rehearse-a-push-deploy-in-lagrange-host` (draft).
- Axonn's `ops/host/lagrange-pin.sh`: `deploy-every-product-with-the-framework-scripts`.

## Non-Goals

- A Mix task around `release.sh`. The deploy job compiles nothing, and
  a Mix task would compile the project in that job (design D2).
- Rendering the host playbook into `_build/host/` at run time. The
  committed `site.yml` already carries a generated header, is checked by
  a gate step
  (`packages/lagrange_kernel/lib/mix/tasks/lagrange.host.playbook.ex:18-22`),
  and is rewritten by `mix lagrange.upgrade`
  (`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:503`).
  `release.sh build` ships `ops/ansible`, so a run-time render would
  change what a release holds.
- A default prewarm dependency set in hosting. The set is the
  generator's, and Axonn's is bound to its own scaffold.
- Changing what any deploy, rollback or build does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: the push hook judges trunk by the remote as well as the ref.
- `deployment`: the CI include ships the release jobs and the framework
  seed, a product writes the include from its pin, and the nightly proof
  runs the routing rig.
- `hosting`: the sandbox image recipe and the Caddy routing rig ship in
  the package.

## Impact

- `gatehouse`: `priv/githooks/pre-push` and the `githooks.push` settings
  (`trunk_remotes`).
- `lagrange_host`:
  - `priv/bin/seed-framework.sh` (new);
  - `Mix.Tasks.Lagrange.Ci.Include` (new);
  - the nightly branch of `roles/loop_host/files/lagrange-prepush`;
  - tests.
- `ci/gate.gitlab-ci.yml`: four templates, and the seed in
  `.lagrange_toolchain`.
- `lagrange_gen`: `mix lagrange.upgrade` runs `lagrange.ci.include` when
  the product's include is the generated one.
- `lagrange_kernel`: the upgrade adds the include check to the
  product's gate, as `gate_host_playbook/1` does
  (`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:660-671`).
- `lagrange_hosting`:
  - `priv/sandbox/Dockerfile` (new);
  - `priv/routing/compose.yml` and `priv/routing/Dockerfile` (new);
  - `Lagrange.Hosting.FullstackImage` and its builder;
  - `Mix.Tasks.LagrangeHosting.Routing` (new);
  - `ops/tiers.exs`'s `runs_in` for `:integration_caddy`.

## Consumers

- **Axonn:**
  - Deletes the copied `.toolchain`, `.catches`, `build`, `deploy`,
    `rollback` and `deploy:unprotected` jobs, `AXONN_LAGRANGE_DIR`,
    `ops/ci/lagrange-pin.sh`, `docker/Dockerfile.sandbox-fullstack`,
    `docker/compose.routing.yml`, `docker/Dockerfile.routing` and
    `docker/run-routing-tests.sh`. That is about 630 lines.
  - Keeps `docker/sandbox-prewarm/`, its gates and its own jobs (prepush,
    nightly, live).
  - Deletes `ops/ci/env.sh` once `let-extensions-extend-the-host`'s
    SCR-001 lands.
  - Cost: one include line, a variables block, and jobs that extend the
    templates.
  - Escape hatch: a product's own job of the same name overrides the
    template's keys, and its own Dockerfile wins over the package's.
- **Reelsberry:** deploys with `mix host.deploy` and has no GitLab
  pipeline, no Docker sandbox and no routing tests today. It gains the
  include and the rig the day it adds any of them, and has nothing to
  delete.

## Assumptions

- GitLab expands CI variables in `tags:` and `resource_group:`, so
  `$LAGRANGE_PRODUCT-deploy` names the deploy runner.
- The build checkout's `deps/lagrange` holds the locked revision
  whenever a pipeline runs, because `mix host.deploy` seeds it
  (`packages/lagrange_host/priv/bin/deploy.sh:103-116`). A pipeline that
  moves the pin before any deploy has sent it still fails, naming
  `mix host.deploy`, as Axonn's does today.
- Nothing in Axonn depends on the sandbox image's user name, only on its
  uid (`Lagrange.Hosting.ImageUser`). Task 5.1 checks this before Axonn
  drops its Dockerfile.
