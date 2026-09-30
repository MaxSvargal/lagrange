# deployment Specification

## Purpose
How a production install is built, migrated and hardened. An install is an
extracted release and nothing else, so every deployment step runs from the
release, hardening is read back rather than assumed, and a deployment ships no
credential of its own. There is no `Ash.Domain` here; the requirements below
are graded by their scenarios alone.

## Requirements

### Requirement: `deployment/FR-001` — every database step is reachable from the release, or it is not a deployment step

A production install is an extracted release and nothing else: no Mix, no
Elixir, no repository checkout. Every step a deployment must perform against the
platform database MUST therefore be invocable through the release's own
entry points, and a step that exists only as a Mix task MUST be treated as
absent rather than as available-by-other-means.

This is residue, not restatement: the migrations already exist
(`apps/axonn/priv/repo/migrations`, 69 of them) and `Ecto.Migrator` already
knows how to apply them. What no declaration can express is that the *only*
caller today is `mix ecto.migrate`, which the deployment artifact does not
contain.

⚠️ **The bootstrap step is genuinely different and MUST NOT be collapsed into
the others.** `Mix.Tasks.Axonn.Db.Roles`' own moduledoc records why: it connects
as a superuser to create `axonn_app`, which is the role the release later
connects *as*. It therefore runs before the release has an identity to run
under, and cannot be an ordinary `bin/axonn eval` step using the release's
configured credentials. Whichever form it takes, it MUST NOT acquire the
release's connection, and the deployment MUST NOT be able to reach a serving
state with the step unrun.

#### Scenario: migrations apply from an extracted release on a host with no Elixir {#deployment/FR-001/S1}

- **WHEN** a release built elsewhere is extracted onto a host that has no Mix,
  no Elixir and no checkout, and its migration entry point is invoked against an
  empty platform database
- **THEN** every migration under `priv/repo/migrations` is applied
- **AND** the schema-migrations table reports the same set a `mix ecto.migrate`
  run over the same database would have produced

#### Scenario: a setup step with no release entry point fails the deployment {#deployment/FR-001/S2}

- **WHEN** a step the deployment requires is reachable only as a Mix task
- **THEN** the deployment reports that step as unavailable and does not reach a
  serving state
- **AND** it MUST NOT report success on the grounds that the remaining steps ran

---

### Requirement: `deployment/FR-002` — hardening is applied and then read back, not applied and assumed

`Axonn.Sandbox.DataStore.harden_platform_database/0` revokes `CONNECT` on the
platform database from `PUBLIC`. The deployment MUST invoke it, and MUST then
consult `platform_database_hardened?/0` and refuse to report a completed
deployment while that answers false.

The read-back is the requirement, not a convenience. `DataStore`'s moduledoc
records how the gap was found — by running the SQL, not by reviewing it — and
what made it invisible: PostgreSQL grants `CONNECT` on every database to
`PUBLIC`, the platform database was created by `mix ecto.create`, and **the
cross-sandbox half of the guarantee passed the whole time**. Sandbox A really
was refused from sandbox B. The scenario everyone pictures worked, so a
deployment that applied the mutation and moved on would look identical whether
the revoke took or not.

A verifier that exists and is never consulted is the same defect one step later.

#### Scenario: a completed deployment has a hardened platform database {#deployment/FR-002/S1}

- **WHEN** the release's database setup entry point has run to completion
- **THEN** `platform_database_hardened?/0` answers true
- **AND** a sandbox credential issued by `Axonn.Sandbox.DataStore` is refused a
  connection to the platform database

#### Scenario: an unhardened database is not a deployed one {#deployment/FR-002/S2}

- **WHEN** the revoke did not take effect, for any reason
- **THEN** the deployment reports itself incomplete and names the hardening step
- **AND** it MUST NOT reach a serving state

---

### Requirement: `deployment/FR-003` — the release's own credential cannot create or drop a database

Privilege separation MUST survive into production as three distinct roles, and
the release MUST connect as the least-privileged of them.

| Role | May | May not |
|---|---|---|
| bootstrap superuser | create `axonn_app` and `axonn_provisioner` | be the release's configured credential |
| `axonn_app` | read and write platform tables, run migrations | create or drop databases or roles |
| `axonn_provisioner` | create and drop sandbox databases and roles | read platform control-plane data |

⚠️ **A superuser passes every test in this repository while violating this.**
That is the reason the requirement is stated at deployment rather than left to
the roles task: a production install configured with a superuser is green
everywhere and separated nowhere. `013-FR-015a`'s Finding V1 names one concrete
cost — a superuser connection still succeeds when the pool is exhausted, so a
deployment that runs as one has hidden a failure mode it actually has.

#### Scenario: the release credential is refused database creation {#deployment/FR-003/S1}

- **WHEN** the platform connects with the credential a deployment configures for
  `Axonn.Repo` and attempts `CREATE DATABASE`
- **THEN** PostgreSQL refuses it
- **AND** the same credential is refused `CREATE ROLE`

#### Scenario: the provisioner is refused control-plane data {#deployment/FR-003/S2}

- **WHEN** the credential configured for `:sandbox_database` attempts to read a
  platform control-plane table
- **THEN** PostgreSQL refuses it

---

### Requirement: `deployment/FR-004` — the toolchain a release is built under is stated once

The Elixir, OTP and Node versions this tree compiles under MUST have exactly one
statement in the repository, and every consumer — CI, a build host, a developer
machine — MUST read that statement rather than restate it.

This matters more for a native release than for a container. A release is an ELF
artifact dynamically linked against the build machine's libc and libcrypto, so
"which toolchain on which base image produced this tarball" is a correctness
property of the artifact. A version restated in a second place can disagree with
the first, and the disagreement is invisible until the artifact refuses to start
on the target.

Evidence: [2026-09-21-migrate-from-a-release-not-a-mix-task](../../changes/archive/2026-09-21-migrate-from-a-release-not-a-mix-task/specs/deployment/spec.md).

#### Scenario: no second statement of a pinned version exists {#deployment/FR-004/S1}

- **WHEN** the repository is searched for a declared Elixir, OTP or Node version
- **THEN** exactly one file declares each
- **AND** CI resolves its toolchain from that file rather than from a literal of
  its own

---

### Requirement: `deployment/FR-005` — a deployment ships no account and no credential of its own

The release MUST NOT create a user, and MUST NOT carry a script that creates
one. The first operator account is produced by registering through the product,
which is the path `017-FR-045` added.

`apps/axonn/priv/repo/seeds.exs` states the reason in its own guard, and it is
not a style preference: the file creates an account whose password is written
in it and then prints that password. In dev that is a convenience; against a
production database it is "an account with known credentials — the whole of an
authentication bypass, seeded by whoever mistyped `MIX_ENV`".

⚠️ **The hazard is not that the seed runs.** A release has no `Mix.env()`, so
the script cannot execute there at all. The hazard is a later well-meant
`Axonn.Release.seed/0` that reimplements it "properly" with an `ADMIN_PASSWORD`
read from the environment — a second path to a state the product already
reaches, differing only in that its credential passes through an environment
file, a deploy log and a process listing.

A platform operator (`operators/FR-002`) is not a user, and creating one is not
a database step. The release MAY expose a command that creates an operator, but
only as an email with no credential: the credential is set in the browser
through a single-use enrollment link the command prints. The rule holds for
operators as for users: no release entry point accepts a password.

This requirement says nothing about whether public registration stays open.
That is an `accounts` decision, and if it closes, the first account needs a
different answer than this one.

#### Scenario: no release entry point creates a user {#deployment/FR-005/S1}

- **WHEN** every database step the deployment performs has run to completion
  against an empty database
- **THEN** the platform holds no user and no organization
- **AND** no entry point the release exposes accepts a password

#### Scenario: the release carries no seeding script {#deployment/FR-005/S2}

- **WHEN** a built release is inspected
- **THEN** it contains no file that creates an account

#### Scenario: creating an operator accepts no credential {#deployment/FR-005/S3}

- **WHEN** the release's operator-create command is inspected and run
- **THEN** it accepts an email and no password, token or secret
- **AND** the operator it creates holds no credential until enrollment

### Requirement: `deployment/FR-027` — the production host carries a browser that starts inside a sandbox

A production host registers only the Beam mechanism and runs no Docker, so the designer's render (`design/FR-214`) and the template recorder (`design/FR-204`) SHALL run there in a Beam sandbox over a browser the provisioner installs: the Playwright client the recorder image pins, and its headless Chromium, with the system libraries it needs under `/usr`. The provisioner SHALL install it only after Chromium has started and taken a screenshot under the confinement a Beam sandbox has (the runtime read-only, no network, no `/tmp`), and SHALL name it to the release only once it has. A release on such a host SHALL run the scripts it was built with, from the run's own directory, never scripts left on the host.

#### Scenario: a browser that does not start confined is never handed to the release {#deployment/FR-027/S1}

- **WHEN** the provisioner installs the browser
- **THEN** it starts Chromium under bwrap with the runtime bound read-only, no network namespace interface and no `/tmp`, before the install replaces the current one
- **AND** a failed start leaves the current browser in place and fails the module
- **AND** the release environment names the browser only when its stamp exists

#### Scenario: a release on a browser host renders in a Beam sandbox with its own scripts {#deployment/FR-027/S2}

- **WHEN** the release runs with `AXONN_BROWSER_ROOT` set and opens a render
- **THEN** it provisions a Beam sandbox, not a Docker one
- **AND** the run's directory holds this release's `render.mjs` and `record.mjs`, a link to the root's client, and a writable temporary directory
- **AND** the command names the root's Chromium and that temporary directory

### Requirement: `deployment/FR-028` — the release serves the admin app on its own host

The release SHALL serve the admin app from the same node as the customer app, on the admin host only (`admin.axonn.io`). The admin host SHALL be configured apart from the customer hosts, with its own TLS certificate entry, its own session keys and its own allowed origin. A deployment without admin configuration SHALL start the customer app normally and leave the admin app off, stating why in its log.

#### Scenario: a deployment with no admin configuration still serves customers {#deployment/FR-028/S1}

- **WHEN** a release starts with no admin host or admin keys configured
- **THEN** the customer endpoints serve normally
- **AND** the log states the admin app is off and names the missing setting

### Requirement: `deployment/FR-029` — operator commands are reachable from the release

Creating, disabling and re-enabling an operator, and ensuring the house tenant, SHALL be callable from the release without Mix. Each SHALL be idempotent where repeating it is meaningful: ensuring the house tenant, disabling a disabled operator, and re-enabling an enabled one.

#### Scenario: the operator command runs from the release {#deployment/FR-029/S1}

- **WHEN** the release's operator-create command is run against a migrated database
- **THEN** an operator exists for that email and an enrollment link is printed
