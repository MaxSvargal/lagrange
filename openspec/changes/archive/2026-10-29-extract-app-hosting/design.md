## Context

Evidence: `git grep` over `apps/axonn/lib/axonn/hosting`.

Outbound references to axonn:

- `Axonn.Routing`: 28 references in 18 files. It is part of the capability
  (`platform/FR-034`) and moves too.
- `Axonn.Repo`: 22 references. It becomes the package's configured repo.
- `Axonn.Studio`: 9 references in 9 files.
- `Axonn.Design`: 5 references in 4 files.
- `Axonn.Workers`: 6 references in 4 publish files, all generic workers.
- `Axonn.PubSub`: 5 references.
- `Axonn.Accounts`: 2 references, both in the renamed-worker shims.

Outbound references to Lagrange cover Config, Resource, Scope, Storage,
AdvisoryLock, Tenancy, Metering, Accounts.Notification and ModelAccess.Api.
All of these sit below the new package.

## Goals / Non-Goals

**Goals:**

- Hosting can be registered or left out by any product.
- axonn's behaviour is unchanged.

**Non-Goals:**

- Generalizing the publish pipeline beyond generated Phoenix apps.

## Decisions

- **The boundary is a product port.** Hosting calls the builder in five
  places, listed in the proposal. Each becomes a callback of
  `Lagrange.Hosting.Product`, which the product names in its extension
  options. Everything else moves.
- **Design-coupled code stays in axonn.**
  - The spec, template and schema are built from `Axonn.Design.Backend`,
    which is builder knowledge.
  - `application_env.ex` and `probe.ex` move. Their design calls go through
    the port.
- **Tenancy and billing coupling.**
  - Every hosting resource is tenant-scoped through `Lagrange.Resource`.
    The move does not change policies.
  - Cross-tenant sweeps use `Lagrange.Resource.PlatformRepo` with
    `authorize?: false` (18 references). They move with their tests
    unchanged, and every sweep stays an idempotent system action.
  - The AI gateway records consumption through `Lagrange.Metering`, which
    is a platform API below the package. That direction is correct.
  - `stripe_connect.ex` and `payment_webhook.ex` are the tenant app's own
    payment connection, not platform billing. They depend on
    `lagrange_payments`, never on axonn billing (checked in task 1.1).
- **Three stages, not one move.**
  1. Inside axonn, put the five builder calls behind the port and register
     hosting as an axonn-local extension through the contract.
  2. Move the modules into the package under `Lagrange.Hosting.*`.
  3. Ship the contraction that renames stored job and effect names, one
     release after stage 2.

  Stage 1 proves the contract and the boundary before any file moves.
- **Who does what.** Lagrange (this change) owns the `lagrange_hosting`
  package skeleton, the `Lagrange.Hosting.Product` behaviour,
  `Lagrange.Hosting.Extension`, the modules it receives in stage 2 and the
  rename statements of both migrations, shipped as templates with tests.
  axonn (`register-hosting-as-an-extension`) owns the port implementation,
  the registration, deleting the moved modules, the renamed-worker shims and
  running both migrations in its releases.
- **Worker shims stay until stage 3 ships.** A rolling deploy runs an old
  node beside a new one; the old node enqueues `Axonn.Hosting.*` workers
  after the expansion ran. axonn's shims, one per renamed worker, delegate
  `perform/1` and are deleted with the contraction.
- **Hosting registered without a port stops the boot.** The extension's
  boot check requires a module implementing `Lagrange.Hosting.Product` in
  its options; without one, publish and preview would fail on a tenant's
  first deploy instead.
- **First consumer.** Hosting is not the extension contract's first real
  consumer. The platform services are, because their callbacks restate
  lists that already exist, so a fault shows up in every product at once.
  Hosting is the contract's acceptance test: it is the first extension to
  use every callback (children, queues, crons, routes, capabilities,
  migrations, boot checks), and the only one that is optional for a
  product.

## Reuse record

- The hosting port in `lagrange_model_access` (`platform_ports/hosting.ex`)
  is reused. It is the engine-facing side.
- `Lagrange.Extension` is reused for registration.
- `20261028000000_move_framework_names` and its contraction migration are
  reused as the job and effect rename pattern.
- `lagrange_payments` is reused for the per-app payment connection.
- `Lagrange.Resource` and `Lagrange.Scope` are reused for tenancy.

## Enforcement

- The domain reference graph (`platform/FR-034/S1`) fails on a platform or
  framework node that names hosting.
- A boundary test fails on a package module that names an `Axonn.` module.
- FR-034/S3 is graded by a boot test of a product that does not register
  the extension.

## Risks / Trade-offs

- **Jobs enqueued under old module names are discarded after the
  deploy.** Mitigation: the worker shims, then the two-release
  contraction, as for `move-the-old-slot-framework-names`.
- **`effect_runs.resource` rows written with old names during the window.**
  An old node records effects under `Axonn.Hosting.*` after the expansion.
  The contraction in stage 3 renames them; until then the old module names
  resolve through the shims.
- **Re-running a migration.** Both match the old prefix only, so a second
  run changes no row.
- **Blast radius.** Stage 2 moves the BEAM sandbox, placement and egress
  code, the tenant isolation boundary for generated apps. The change is
  marked `coupled`; whether it is `critical` (human-authored) is an open
  question.
- **Stage 2 is a large diff, roughly 170 files and 120 tests.**
  Mitigation: it is mechanical after stage 1. Run axonn's hosting suites
  before and after and require equal results.
- **The live production hosting path.** Mitigation: stage 1 changes no
  module name. Stage 2 deploys behind the unchanged capability. Rolling
  back is the prior release, because tables are unchanged.
- **Extraction ahead of a second consumer.** This is recorded as the user's
  decision. The incubating marker keeps the package's lib out of this
  proposal's paths.

## Open Questions

Resolved by the user, 2026-10-29, taking the recommended option:

- This change and axonn's `register-hosting-as-an-extension` stay
  `critical`: stage 2 moves sandbox-boundary code
  (`openspec/config.yaml:81-87` in axonn).
- The AI gateway stays in the hosting package. Generated apps, which only
  hosting runs, are its one caller; it moves to its own package when a
  second caller appears.
