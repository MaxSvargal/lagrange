# deployment Specification

## Purpose
How a production install is built, migrated and hardened. An install is an
extracted release and nothing else, so every deployment step runs from the
release, hardening is read back rather than assumed, and a deployment ships no
credential of its own. There is no `Ash.Domain` here; the requirements below
are graded by their scenarios alone.

## Requirements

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

Evidence: [2026-09-21-migrate-from-a-release-not-a-mix-task](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-09-21-migrate-from-a-release-not-a-mix-task/specs/deployment/spec.md).

#### Scenario: no second statement of a pinned version exists {#deployment/FR-004/S1}

- **WHEN** the repository is searched for a declared Elixir, OTP or Node version
- **THEN** exactly one file declares each
- **AND** CI resolves its toolchain from that file rather than from a literal of
  its own

---

### Requirement: `deployment/FR-007` — what differs between the build and the run is resolved at run time

No credential and no host-dependent setting may be compiled into a release.
Anything whose correct value depends on *where the artifact runs* MUST be read
in `config/runtime.exs`, and a required one MUST make the node refuse to boot
when absent rather than fall back to a default.

Evidence: [2026-10-08-stand-up-the-production-host](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

| Key | Site | Baked value |
|---|---|---|
| `config :axonn, :sandbox_database` | `config/config.exs:133` | `username: "axonn_provisioner"`, `password: "provisioner"` |
| `AXONN_SANDBOX_MECHANISMS` | `config/config.exs:197` | whatever the build shell held |

The first is not subtle, only quiet: a literal password in a compiled artifact
is the same password on every host that runs it.

#### Scenario: the release carries no credential literal {#deployment/FR-007/S1}

- **WHEN** a built release's compiled configuration is inspected
- **THEN** no PostgreSQL password appears in it

#### Scenario: a missing required credential stops the boot {#deployment/FR-007/S2}

- **WHEN** the node starts in production with the sandbox provisioner's password
  absent from the environment
- **THEN** it refuses to boot and names the variable
- **AND** it MUST NOT start with a default

#### Scenario: the mechanism registry is a fact about the host, not the build {#deployment/FR-007/S3}

- **WHEN** a release built with no mechanism named is started on a host whose
  environment names one
- **THEN** the registry holds that mechanism

---

### Requirement: `deployment/FR-030` — the database pool covers every holder of a connection

The platform's database pool SHALL, unless a deployment sets its size, hold
enough connections for the node's request handlers, every background job slot
and every agent stage slot at once. A node SHALL warn at boot, and SHALL NOT
refuse to boot, when the database server has no room for a second pool of the
same size.

#### Scenario: the derived pool counts requests, job slots and stage slots {#deployment/FR-030/S1}

- **WHEN** a node with 8 schedulers runs job queues of 10 and 4 slots, a paused
  queue, and 10 stage slots
- **THEN** its pool holds 16 + 14 + 10 connections

#### Scenario: a size the deployment sets is kept {#deployment/FR-030/S2}

- **WHEN** a deployment sets the pool size to a number
- **THEN** the pool holds that number, and an unset size takes the derived one

#### Scenario: a server without room for a second pool is named {#deployment/FR-030/S3}

- **WHEN** the server's free connections are fewer than the pool size
- **THEN** the node logs a warning that names the pool size and the free count
- **AND** a server with room produces no warning

### Requirement: `deployment/FR-031` — a PostgreSQL major upgrade is one command

The host SHALL upgrade its `tenants` and `platform` clusters to a new
PostgreSQL major with one command. Without `--apply` the command SHALL change
nothing and SHALL fail when the upgrade could not go ahead. With `--apply` it
SHALL dump each cluster before changing it, keep every database, role and
extension, update every extension to the new major's default version, keep
each cluster's name and port, leave no cluster on the old major, and remove
the old major's packages only after the upgraded clusters pass the health
checks. On a host already on the new major, `--apply` SHALL update outdated
extensions and remove leftover old-major packages without a dump or a stop,
and SHALL change nothing when there are none.

#### Scenario: a check changes nothing {#deployment/FR-031/S1}

- **WHEN** the command runs without `--apply` on a host with 17 clusters
- **THEN** it exits 0 and both clusters still run 17 on their ports

#### Scenario: an upgrade keeps the data and the ports {#deployment/FR-031/S2}

- **WHEN** the command runs with `--apply` on a host with 17 clusters
- **THEN** `platform` runs 18 on 5432 and `tenants` runs 18 on 5433, every
  row and every `vector` extension is still there, every extension is at
  18's default version, a new database created
  from `template1` has `vector`, and no 17 cluster remains
- **AND** a readable dump of each 17 cluster is kept

#### Scenario: a second run changes nothing {#deployment/FR-031/S3}

- **WHEN** the command runs with `--apply` on a host already on 18
- **THEN** it exits 0, takes no dump and stops nothing

#### Scenario: a host on the new major converges without a stop {#deployment/FR-031/S4}

- **WHEN** the command runs with `--apply` on a host already on 18 where a
  database has an extension older than 18's default version
- **THEN** it exits 0, the extension is at 18's default version, and it
  takes no dump and does not run the provisioner

---

### Requirement: `deployment/FR-020` — what is deployed is what was tested, and it says which commit it is

The release the deploy stage installs MUST be built from the same commit the
test stage passed, and the installed artifact MUST carry that commit
identifier in a form readable from the running node. A deploy started by
hand MUST build exactly a commit, and MUST refuse a working tree with
changes that commit does not hold.

A pipeline that tests one tree and builds another is not a gate, it is two
unrelated jobs that happen to run in order.

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

#### Scenario: the running node names the commit that was tested {#deployment/FR-020/S1}

- **WHEN** a deployment completes
- **THEN** the commit the running release reports equals the commit the test
  stage ran against
- **AND** that value is readable from the node without consulting the pipeline

#### Scenario: a ref that moved mid-pipeline does not ship {#deployment/FR-020/S2}

- **WHEN** the branch advances after the test stage and before the deploy stage
- **THEN** the deploy stage builds the original commit, or it refuses
- **AND** it MUST NOT build whatever the ref now points at

#### Scenario: a hand deploy of a dirty tree is refused {#deployment/FR-020/S3}

- **WHEN** a deploy is started by hand from a checkout with an uncommitted or untracked change
- **THEN** it refuses before sending anything to the host, naming the changed paths
- **AND** from a clean checkout it ships the release keyed by that commit, through the pipeline's own activation

---

### Requirement: `deployment/FR-021` — the identity that runs pipeline code cannot reach production

The account executing pipeline jobs MUST NOT be able to read the platform's
environment file, connect to the platform database, or reach the edge's
configuration socket. The account permitted to restart the platform MUST be a
different account, MUST accept only protected refs, and MUST have no capability
beyond the named units it restarts.

A pipeline job is arbitrary code from any branch — that is its purpose, not a
weakness in it. What makes it safe to run on a production host is that the
production host's secrets are not reachable from where it runs, and this is a
property to be tested rather than arranged and believed.

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

#### Scenario: pipeline code cannot read the platform's secrets {#deployment/FR-021/S1}

- **WHEN** a job runs as the build account and attempts to read the platform's
  environment file, open a connection to the platform database, or open the
  edge's admin socket
- **THEN** each attempt is refused by the operating system
- **AND** the refusal is a permission error, not an absent file

#### Scenario: the deploy account can restart the platform and do nothing else {#deployment/FR-021/S2}

- **WHEN** the deploy account invokes any privileged command other than the
  named unit operations
- **THEN** it is refused
- **AND** the named unit operations still succeed

#### Scenario: an unprotected ref cannot reach the deploy stage {#deployment/FR-021/S3}

- **WHEN** a pipeline runs on a ref that is not protected
- **THEN** the deploy stage does not execute
- **AND** its absence is reported, not silently skipped as success

---

### Requirement: `deployment/FR-022` — a build cannot starve the platform it is a pipeline for

Pipeline jobs MUST execute inside a resource-capped slice whose CPU, memory and
IO limits are set against this host's measured capacity, and the platform's
serving unit MUST remain responsive while a build is running.

This is the same answer the platform already gives for tenant code, applied to
its own build. The reason it must be measured rather than asserted is that a
compile of an Elixir umbrella with a browser test suite is the heaviest thing
this box will ever run, and the symptom of getting it wrong is a request
timeout during someone else's merge request.

#### Scenario: the platform still answers during a build {#deployment/FR-022/S1}

- **WHEN** a full pipeline is running
- **THEN** the platform continues to answer requests within its normal latency
- **AND** the build's resource consumption stays within the slice's limits

#### Scenario: one pipeline at a time {#deployment/FR-022/S2}

- **WHEN** a second pipeline is triggered while one is running
- **THEN** it queues rather than executing concurrently

---

### Requirement: `deployment/FR-023` — a deployment carries no remote credential

The deploy stage MUST NOT use an SSH key, a registry credential, or any secret
that would grant access to this host from off it. Deployment is a local
operation on the machine the pipeline already runs on.

The runner being on the box is what makes this possible, and it is most of the
justification for the arrangement: a pipeline that deploys over SSH must hold a
key that reaches production, stored where the pipeline can read it, which is the
same place the pipeline's untrusted code runs.

#### Scenario: no credential in the pipeline reaches this host {#deployment/FR-023/S1}

- **WHEN** the pipeline's variables and files are enumerated
- **THEN** none is an SSH key, registry credential, or token granting access to
  the production host
- **AND** a deployment completes without one

---

### Requirement: `deployment/FR-024` — the toolchain a pipeline builds under is the same single statement the release is pinned by

The pipeline MUST read Elixir, OTP and Node versions from the repository's
single pin, and MUST NOT restate any of them.

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

#### Scenario: changing the pin changes what the pipeline builds under {#deployment/FR-024/S1}

- **WHEN** the pinned version is changed in the single pin file
- **THEN** the pipeline builds under the new version with no other edit
- **AND** no pipeline file names a version

---

### Requirement: `deployment/FR-026` — a failed deployment leaves the previous release serving

The deploy stage MUST verify the new release answers before it is considered
deployed, and MUST NOT stop the previous release until it does. The previous
release MUST remain installed and startable without a rebuild.

A restart that fails leaves nothing serving, and the pipeline that caused it has
already reported. The deployment is not the restart; it is the restart plus the
proof, and without the second half the first half is an outage with a green
checkmark above it.

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

#### Scenario: a release that does not answer is rolled back {#deployment/FR-026/S1}

- **WHEN** the newly installed release fails to answer within the deploy stage's
  health window
- **THEN** the previous release is still serving and was never stopped
- **AND** the pipeline reports failure

#### Scenario: rollback needs no rebuild {#deployment/FR-026/S2}

- **WHEN** a rollback is performed
- **THEN** it completes without compiling anything
- **AND** the restored release reports the commit it was built from

### Requirement: `deployment/FR-025` — CI runs the gates developers run

`.gitlab-ci.yml` MUST be the only pipeline definition. Each of its checking
jobs MUST run one gate a developer runs — `mix precommit`, `mix prepush` or
`mix gatehouse.run <gate>` for a gate `Ops.Gates` lists — after setup
commands only. A check that CI would run and no gate runs MUST become a gate
step first. The one exception is `conformance`, which runs an external kit's
suite against the pinned pawl.

A job with its own script drifts from the check a developer runs, and its
failure cannot be reproduced locally with one command.

#### Scenario: every checking job runs a gate {#deployment/FR-025/S1}

- **WHEN** each `gate`-stage job of `.gitlab-ci.yml` other than `conformance`
  is read
- **THEN** it runs a gate command `Ops.Gates.tables/0` names
- **AND** every other `mix` command it runs is a setup task

#### Scenario: GitLab is the only pipeline {#deployment/FR-025/S2}

- **WHEN** the repository is read
- **THEN** there is no `.github/workflows/` and no `ops/ci/successors.yml`

### Requirement: `deployment/FR-033` — host state is declared in one tree, and drift is found the same day

Every piece of host state the platform depends on (packages, accounts,
units and slices, kernel settings, firewall, edge, database clusters and
their roles, storage, release layout) SHALL be declared in one Ansible tree
in the repository, applied idempotently, and SHALL end with read-backs that
probe the running system (`axonn-deployment/FR-002`, `deployment/FR-006`). A check
run SHALL report drift without changing anything, and SHALL run on the host
at least daily; drift SHALL reach the operator as an alert naming the role
and the task. A second converge on a converged host SHALL change nothing.

#### Scenario: a hand edit on the host is reported {#deployment/FR-033/S1}
- **GIVEN** a converged host on which someone edits a declared file by hand
- **WHEN** the daily check runs
- **THEN** the operator is alerted with the role, the task and the diff, and the file is unchanged by the check

#### Scenario: converging twice changes nothing {#deployment/FR-033/S2}
- **WHEN** a role is converged twice on a fresh VM with the host's kernel
- **THEN** the second run reports no change and every read-back passes

### Requirement: `deployment/FR-034` — the platform writes only per-tenant runtime state on its host

At run time the platform SHALL create, change or remove on its host only
per-tenant runtime state: tenant databases and roles, their credentials,
sandbox stores and prewarmed images. Its boot checks SHALL read host state
and refuse to serve when a precondition fails, naming it. They SHALL NOT
write host state. Host state the platform needs and cannot find SHALL be
reported as a missing role in the Ansible tree, not created by the
platform.

#### Scenario: a missing facility stops boot and names the role {#deployment/FR-034/S1}
- **GIVEN** a host whose sandbox slice is absent
- **WHEN** the platform boots
- **THEN** it refuses to serve sandboxes, naming the slice and the role that declares it, and it creates no slice

### Requirement: `deployment/FR-070` — a deploy interrupts nobody using the platform

A deploy SHALL start the new release beside the serving one and move
traffic to it only after it answers its health check, and the edge SHALL
NOT restart during a deploy. The outgoing release SHALL stop receiving new
requests before it stops, finish the requests it holds, and close its live
sessions in batches so that each reconnects to the new release. A
reconnected session SHALL keep the input the person had typed and not yet
submitted. When the new release ships different browser assets, a page
still running the old assets SHALL offer a reload and SHALL NOT force one.

#### Scenario: requests during a deploy all succeed {#deployment/FR-070/S1}

- **GIVEN** a client sending requests through the edge without pause
- **WHEN** a deploy runs from start to finish
- **THEN** no request is answered with a 5xx by the edge or the platform
- **AND** the edge's process is the same before and after the deploy

#### Scenario: a live session moves to the new release with its input {#deployment/FR-070/S2}

- **GIVEN** a signed-in person on a LiveView page who has typed into a form and not submitted it
- **WHEN** the release serving that page drains
- **THEN** the page reconnects to the other release without a full page load
- **AND** the form still holds what the person typed, and submitting it succeeds

#### Scenario: changed assets offer a reload {#deployment/FR-070/S3}

- **GIVEN** a page loaded from a release whose asset digest differs from the release it reconnects to
- **WHEN** it reconnects
- **THEN** the page shows a notice offering a reload, and the page is not reloaded until the person chooses it

#### Scenario: a release that never becomes healthy takes no traffic {#deployment/FR-070/S4}

- **WHEN** the new release does not answer its health check within the deploy's health window
- **THEN** it is stopped, every request in the meantime is served by the release that was serving, and the deploy reports failure

### Requirement: `deployment/FR-071` — two releases serving at once behave as one platform

While two releases run during a deploy, a broadcast published on either
SHALL reach subscribers on both, including an instruction to end a
person's sessions. A scheduled job or a job of a queue limited to one at a
time SHALL NOT run on both at once. A background job or an agent stage
running on the outgoing release SHALL either finish there within the drain
window or be handed back for the other release to resume without waiting
for a lapse longer than that window.

#### Scenario: an ended session ends on both releases {#deployment/FR-071/S1}

- **GIVEN** a person with a live session on the outgoing release
- **WHEN** their sessions are ended through the incoming release
- **THEN** the live session on the outgoing release is disconnected

#### Scenario: a run's progress reaches a page on the other release {#deployment/FR-071/S2}

- **GIVEN** an agent stage running on the outgoing release and a person watching that run on a page served by the incoming release
- **WHEN** the stage records progress
- **THEN** the page shows it without a reload

#### Scenario: a singleton queue runs once across both releases {#deployment/FR-071/S3}

- **WHEN** both releases run and a job of a queue limited to one at a time is due
- **THEN** at most one release executes a job of that queue at any moment

#### Scenario: work the outgoing release could not finish is resumed promptly {#deployment/FR-071/S4}

- **GIVEN** a job and an agent stage still running on the outgoing release when its drain window ends
- **WHEN** it stops
- **THEN** both are available to the incoming release within a minute of the stop, and neither is run twice concurrently

### Requirement: `deployment/FR-072` — migrations leave the schema usable by the release still serving

A platform migration SHALL be checked before it merges: a drop, a rename,
a narrowing type change, or an operation the check cannot read SHALL be
refused unless the migration is marked as a contraction. An `execute` of
a literal `CREATE EXTENSION IF NOT EXISTS <name>` SHALL read as additive,
and a publish SHALL apply it. Setup SHALL
apply migrations with a lock wait bounded to seconds, SHALL retry a
migration that could not get its lock, and SHALL bound each statement's
time. A migration that fails SHALL leave the serving release serving.

#### Scenario: a drop without the contraction mark is refused {#deployment/FR-072/S1}

- **WHEN** a change adds a platform migration that removes a column and is not marked as a contraction
- **THEN** the gate fails naming the migration and the operation
- **AND** the same migration marked as a contraction passes

#### Scenario: a migration waits on a lock without blocking traffic {#deployment/FR-072/S2}

- **GIVEN** a transaction holding a lock on a table a migration alters
- **WHEN** setup runs that migration
- **THEN** the migration gives up its lock wait within the bound and retries, reads and writes of that table keep succeeding meanwhile, and the migration applies once the lock is free

#### Scenario: a failed migration keeps the old release serving {#deployment/FR-072/S3}

- **WHEN** a migration fails during a deploy
- **THEN** the new release is not started, the serving release answers throughout, and the deploy reports the failing migration

#### Scenario: an extension created if absent passes the check {#deployment/FR-072/S4}

- **WHEN** a change adds a migration whose only operation is `execute "CREATE EXTENSION IF NOT EXISTS vector"`
- **THEN** the gate passes without a contraction mark

#### Scenario: an extension created without the guard is refused {#deployment/FR-072/S5}

- **WHEN** a change adds a migration whose only operation is `execute "CREATE EXTENSION vector"`
- **THEN** the gate fails naming the migration and the statement as unclassifiable

#### Scenario: a publish applies the guarded extension {#deployment/FR-072/S6}

- **WHEN** the classifier reads a migration whose only operation is `execute "CREATE EXTENSION IF NOT EXISTS vector"`
- **THEN** the operation is `:additive`, so a publish applies it and withholds nothing

### Requirement: `deployment/FR-091` — the sandbox gateway has its own lifecycle

Each sandbox host SHALL run its sandbox gateway as a unit separate from
the platform release units. A platform deploy SHALL NOT restart the
gateway. A gateway upgrade SHALL be a separate operator step. The deploy
SHALL report that step when it is due, and the step SHALL report how many
sandboxes it relaunched. The gateway SHALL hold no platform secret, cookie
or database credential, and no capability in the host's initial user
namespace. The upgrade SHALL NOT switch the platform to a gateway that
cannot launch a confined sandbox: it SHALL put back and restart the
gateway that ran before and refuse the switch, and only when none ran or
that one cannot launch either SHALL the platform launch sandboxes itself
and the deploy record why.

#### Scenario: a deploy leaves the gateway running {#deployment/FR-091/S1}
- **GIVEN** a host with a running gateway
- **WHEN** a platform deploy builds, installs and switches to a new release
- **THEN** the gateway unit's invocation id is unchanged

#### Scenario: a gateway upgrade relaunches and reports {#deployment/FR-091/S2}
- **GIVEN** a deploy whose ex_sandbox version differs from the running gateway's
- **WHEN** the deploy finishes, and then the operator runs the gateway upgrade
- **THEN** the deploy names the pending upgrade, and the upgrade reports the count of sandboxes relaunched, each running afterwards

#### Scenario: the gateway holds no platform secret {#deployment/FR-091/S3}
- **WHEN** the gateway unit's environment and readable files are listed on a converged host
- **THEN** none is a platform secret, an Erlang cookie of the platform or a database credential

#### Scenario: the gateway holds no host capability {#deployment/FR-091/S4}
- **WHEN** the gateway unit is read on a converged host
- **THEN** it grants no ambient or bounded capability, and its command runs under the same user-namespace wrapper as the platform release

#### Scenario: a gateway that cannot launch is not switched to {#deployment/FR-091/S5}
- **GIVEN** a gateway whose probe sandbox fails to start
- **AND** no gateway ran before it, or the one that did fails its probe too
- **WHEN** the operator runs the gateway upgrade
- **THEN** the gateway unit is stopped, its socket is gone, the deploy is recorded `degraded` with the probe's error, and the next sandbox start is launched by the platform

### Requirement: `deployment/FR-093` — host resources are named per product

Every per-product host resource SHALL derive its name from the product's
name: its database and role, OS user and group, install, config, state and
storage directories, units, slice, env file and Erlang node names. Host-wide
resources SHALL carry the framework's name. A host's existing product SHALL converge with no
change to its derived names.

#### Scenario: the production host is unchanged {#deployment/FR-093/S1}

- **WHEN** the role tests converge an inventory with `lagrange_product: axonn`
- **THEN** the role, database, user, paths, units, slice and env file equal today's `axonn` names

#### Scenario: a second product gets its own names {#deployment/FR-093/S2}

- **WHEN** an inventory adds `lagrange_product: reelsberry` with its own port base
- **THEN** its role is `reelsberry_app`, its env file `/etc/reelsberry/reelsberry.env`, its nodes `reelsberry_<slot>@127.0.0.1`

#### Scenario: a host-wide rename leaves one unit and converges again cleanly {#deployment/FR-093/S3}

- **WHEN** a host with an owner and a guest product converges, and then converges again
- **THEN** only the `lagrange-*` host-wide units and the guest's own units are enabled, and the guest's helper and status reader are files of its own
- **AND** the second run reports no change

### Requirement: `deployment/FR-094` — one host serves several products

A host inventory SHALL list one or more products. Shared roles SHALL run
once per host, and per-product roles once per product with that product's
names. A converge SHALL refuse an inventory where two products' port bases
or dist ports overlap, before any change, naming both products and the
port. Backups, restore drills and alerts SHALL cover every listed product
and name the product. One product's database role and OS user SHALL NOT
read another product's database, env file or state directory. A deploy or
backup failure of one product SHALL NOT stop or roll back another's. A
converge SHALL NOT stop a product on the host's marker alone: retiring one
is named in the inventory, and a marker the inventory does not name stops
the converge before any change. A host owner's inventory names the products
in `lagrange_products` and `lagrange_host_guests`, and the ledger on disk
SHALL NOT count for it. A guest's inventory also counts the products in the
ledger. Retiring a product SHALL be named only in the owner's inventory.

#### Scenario: two products converge side by side {#deployment/FR-094/S1}

- **WHEN** an inventory lists `axonn` and `reelsberry` with distinct port bases
- **THEN** both serve, the Caddyfile imports both site files, and the firewall opens both dist port sets

#### Scenario: overlapping ports are refused {#deployment/FR-094/S2}

- **WHEN** two products declare the same port base
- **THEN** converge stops before any change and names both products and the port

#### Scenario: a backup covers every product {#deployment/FR-094/S3}

- **WHEN** the backup timer runs on a two-product host
- **THEN** each product's database is dumped and the drill restores each

#### Scenario: one product cannot read another's data {#deployment/FR-094/S4}

- **WHEN** two products are converged on one host
- **THEN** `reelsberry_app` cannot connect to `axonn_prod`, and the `reelsberry` OS user cannot read `/etc/axonn/axonn.env` or `/var/lib/axonn`
- **AND** the same holds the other way round

#### Scenario: two products deploy at once {#deployment/FR-094/S5}

- **WHEN** a deploy of `axonn` and a deploy of `reelsberry` start on one host at the same time
- **THEN** both run, each under its own deploy lock
- **AND** a second deploy of the same product waits for the first

#### Scenario: one product's failed backup does not skip the others {#deployment/FR-094/S6}

- **WHEN** the dump of one product's database fails during the backup run
- **THEN** the other products' dumps complete
- **AND** the alert names the product whose dump failed

#### Scenario: a product removed from the inventory keeps its data {#deployment/FR-094/S7}

- **WHEN** a product is named in `lagrange_products_removed` and the host converges
- **THEN** its units stop and are disabled
- **AND** its database, state directory and backups stay, and the converge prints their paths

#### Scenario: a converge meets a product its inventory does not name {#deployment/FR-094/S8}

- **WHEN** a host carries the production marker of a product the inventory neither lists nor names in `lagrange_products_removed`
- **THEN** the converge stops before any change and names that product
- **AND** the product's units, the shared files and the firewall stay as they were

### Requirement: `deployment/FR-095` — a product's host playbook is derived from its extensions

The host playbook SHALL apply the kernel's roles, then the roles of each
extension the product registers in registration order, then the roles of
each library the product depends on, then the product's own roles. A role
whose extension the product does not register SHALL NOT run. Deriving the
playbook again from the same declaration SHALL produce the same files. The
host scripts SHALL find the product and its playbook from the product's
host configuration, whatever the working directory, and SHALL refuse a
playbook that is not installed before they change anything. A product whose
`site.yml` is generated SHALL run the drift check in its precommit gate, and
`mix lagrange.upgrade` SHALL derive the playbook again before that gate.

#### Scenario: axonn's playbook is unchanged {#deployment/FR-095/S1}

- **WHEN** the playbook is derived for axonn's declaration
- **THEN** its role list equals today's `ops/ansible/site.yml` order

#### Scenario: a product without hosting gets no sandbox roles {#deployment/FR-095/S2}

- **WHEN** the playbook is derived for a product that does not register hosting
- **THEN** it contains no sandbox slice, gateway or sandbox database role
- **AND** it contains confinement's generic part, which bwrap users need

#### Scenario: a script runs from any directory {#deployment/FR-095/S3}

- **WHEN** `pg-upgrade.sh` runs from a directory other than the product root
- **THEN** it reads the product's playbook from the product's host configuration

#### Scenario: a library's roles follow the dependency {#deployment/FR-095/S4}

- **WHEN** the playbook is derived for a product that depends on `lagrange_browser` and registers no extension that ships browser roles
- **THEN** the browser role runs after the extension roles

#### Scenario: a committed playbook that drifted is reported {#deployment/FR-095/S5}

- **WHEN** the playbook is derived twice from one declaration, and then once with `--check` after the committed `site.yml` was edited by hand
- **THEN** the two runs write identical files
- **AND** the check run exits non-zero naming `site.yml`

#### Scenario: the upgrade gates a generated playbook {#deployment/FR-095/S6}
- **WHEN** the kernel's upgrader runs over a product whose `site.yml` starts with the generated header
- **THEN** its `.gatehouse.exs` precommit list holds `{:"host playbook", Mix.Tasks.Lagrange.Host.Playbook}` once, and a second run changes nothing

#### Scenario: a pin bump derives the playbook again {#deployment/FR-095/S7}
- **WHEN** `mix lagrange.upgrade` runs on a product with a generated `site.yml`
- **THEN** `mix lagrange.host.playbook` runs after the upgraders and before `mix precommit`

#### Scenario: a missing playbook is refused first {#deployment/FR-095/S8}
- **WHEN** `pg-upgrade.sh --apply` runs with a playbook path that does not exist
- **THEN** it exits 1 naming the path before the root check and before any cluster changes

### Requirement: `deployment/FR-096` — host tasks preview and report as data

Every host task that changes a host SHALL accept `--dry-run`, which SHALL
print the commands it would run and the host, and SHALL run none of them.
Every host task SHALL accept `--json`, which SHALL print its items as JSON
objects with a status, an item, a detail and, for a failing item, the next
command to run. Every failing item SHALL name its next command in the text
output too. `mix host.converge --check` SHALL run to the end of the play on a host the
converge has not touched yet, unless a refusal stops it.

#### Scenario: a dry-run deploy touches nothing {#deployment/FR-096/S1}

- **WHEN** `mix host.deploy --dry-run` runs
- **THEN** it prints the push and the remote deploy command and makes no remote call

#### Scenario: status prints as JSON {#deployment/FR-096/S2}

- **WHEN** `mix host.status --json` runs and one unit has failed
- **THEN** it prints one object per item, and the failed unit's object names the command to read its logs

#### Scenario: a failure names the next command {#deployment/FR-096/S3}

- **WHEN** a deploy succeeds and the status finds a failing item
- **THEN** the output ends with the command that moves that item forward

#### Scenario: a check on a fresh host reaches the last role {#deployment/FR-096/S4}

- **WHEN** `mix host.converge --check` runs on a host with no serving account, so the tasks that read its uid fail
- **THEN** those failures are ignored, and no conditional evaluated outside the play's `ignore_errors` stops the run before the last role

#### Scenario: a rehearsal runs production's Ansible {#deployment/FR-096/S5}

- **WHEN** `mix host.rehearse` runs Molecule
- **THEN** the run takes the `ansible-core` that `tools.pin` holds, the one a converge takes

### Requirement: `deployment/FR-098` — a product without hosting converges and deploys with the derived playbook

A product that registers no hosting extension SHALL converge with the
playbook derived from its declaration, with no inventory override of a
kernel role's accounts, asserts or probes. The kernel SHALL create the
product's build and cutover accounts. Checks that serve hosted apps SHALL
run only when the extension that ships them is registered. `host.deploy`
SHALL deploy a product that ships no deploy script of its own. A
rehearsal SHALL NOT share a container or port with another rehearsal.

#### Scenario: a kernel-only product converges twice to no change {#deployment/FR-098/S1}

- **WHEN** the derived playbook converges a product that registers no extension, in a container
- **THEN** the converge succeeds, a second converge changes nothing
- **AND** the product's serve, build and cutover accounts exist

#### Scenario: hosting's checks follow the extension {#deployment/FR-098/S2}

- **WHEN** the playbook is derived for a product that registers hosting, and for one that does not
- **THEN** only the first one's `extensions.yml` turns on the capability check and the internal ask, and the extension requires no line of the release's env file

#### Scenario: a product without a deploy script deploys {#deployment/FR-098/S3}

- **WHEN** `host.deploy --dry-run` runs in a product with no `ops/host/deploy.sh`
- **THEN** it runs Lagrange's deploy script with `LAGRANGE_PRODUCT` set to the product

#### Scenario: two rehearsals run side by side {#deployment/FR-098/S4}

- **WHEN** two molecule runs start at once
- **THEN** each uses its own container name and ssh port
- **AND** each removes only its own container

#### Scenario: every product's objects are synced {#deployment/FR-098/S5}

- **WHEN** the backups role runs on a host with two products
- **THEN** the objects sync copies each product's assets bucket

### Requirement: `deployment/FR-053` — the framework states the service pins once

The framework's `services.env` SHALL be the one statement of each service
version. A product's `services.env` SHALL be optional and SHALL hold only the
pins it overrides. Every consumer (the generated host variables, the test kit)
SHALL read the framework's file with the product's merged over it. The kernel's
upgrader SHALL drop each product line equal to the framework's, remove a file
left with no pin, and name each override.

#### Scenario: a product without services.env runs the framework's pins {#deployment/FR-053/S1}
- **WHEN** a product with no `services.env` converges its generated playbook
- **THEN** each `lagrange_<pin>` variable is the framework's value

#### Scenario: a product's file overrides only what it names {#deployment/FR-053/S2}
- **WHEN** a product's `services.env` sets one pin
- **THEN** that pin reads the product's value and every other pin the framework's

#### Scenario: the upgrade drops the copies and names the overrides {#deployment/FR-053/S3}
- **WHEN** the upgrader runs over a product file that repeats one framework pin and changes another
- **THEN** the repeated line goes, the changed one stays and is named in a notice, and a file that only repeats pins is removed

### Requirement: `deployment/FR-083` — a product runs its host from the host packages and its own data

The host roles, host scripts and operator tasks that name no product SHALL
live in `packages/lagrange_host` and the packages that ship
`priv/ansible/roles`. A product SHALL provision, deploy, read the health of
and roll back its host through those packages, holding in its own tree only
its configuration (`ops/host.exs`, inventory, playbook) and the roles no other
product runs. A file under `packages/lagrange_host` SHALL NOT name a product,
a product's release or a path under `apps/`. A built release SHALL carry the
`priv` of every package that ships roles, at `packages/<package>/priv`.

#### Scenario: a second product deploys with data alone {#deployment/FR-083/S1}
- **WHEN** a product with a `host.exs`, an inventory and a playbook naming only package roles runs `mix host.converge` then `mix host.deploy` against a rehearsal host
- **THEN** its release is built, activated and reported by `mix host.status`, with no file copied from another product

#### Scenario: a product name in the package is refused {#deployment/FR-083/S2}
- **WHEN** a file under `packages/lagrange_host` names `reelsberry`, the builder's release, or a path under `apps/`
- **THEN** precommit fails naming the file and line

#### Scenario: a product's own role overrides the package's {#deployment/FR-083/S3}
- **WHEN** a product's roles path holds a role with the same name as a package role
- **THEN** `mix host.converge` runs the product's role

#### Scenario: the release carries every roles package {#deployment/FR-083/S4}
- **WHEN** `release.sh build` runs beside packages of which two ship `priv/ansible/roles` and one does not
- **THEN** the release holds `packages/<package>/priv` for the two and nothing for the third

### Requirement: `deployment/FR-084` — the shell rules are gatehouse's, scoped by each product

The shell source rules (early-exit grep under pipefail, GNU `stat` first,
bash 3.2 in operator scripts, raw account switches, account-name literals)
SHALL be `Gatehouse.SourceRules.Shell`, and the scripts each rule covers
SHALL be set in the product's `.gatehouse.exs`.

#### Scenario: a product's scripts are covered by its own globs {#deployment/FR-084/S1}
- **WHEN** a product sets its operator script globs in `.gatehouse.exs` and one of those scripts uses `mapfile`
- **THEN** precommit fails naming the file and line, and a script outside the globs is not checked

### Requirement: `deployment/FR-089` — setup moves data before the contraction that needs it
When a pending platform migration is marked as a contraction, setup SHALL apply the pending migrations before it, then run the data moves it depends on, then apply it and the migrations after it. A move that fails SHALL leave the contraction and every migration after it unapplied, and setup SHALL report the move's message.

#### Scenario: the move sees the expansion applied and the contraction pending {#deployment/FR-089/S1}
- **GIVEN** three pending migrations: an expansion adding a column, a contraction removing another, and a later expansion
- **WHEN** setup migrates
- **THEN** the move runs while the added column exists and the removed one still does, and afterwards all three are applied

#### Scenario: a failed move applies nothing from the contraction on {#deployment/FR-089/S2}
- **GIVEN** the same three pending migrations
- **WHEN** the move answers an error naming a column and a row count
- **THEN** setup answers that error, only the first expansion is applied, and the contraction's column is still there

### Requirement: `deployment/FR-090` — a guarded contraction names its moves, and setup runs those
A contraction whose migration refuses on the data it finds SHALL name, in its own source, every data move that empties what it guards on, and the migration gate SHALL refuse a guarding contraction that names none. Setup SHALL run, before each pending contraction, the moves that contraction names and no others, and SHALL refuse a named move it cannot load before applying the contraction.

#### Scenario: setup runs the moves a pending contraction names {#deployment/FR-090/S1}
- **GIVEN** a pending contraction naming a move, and the product's setup passing no moves of its own
- **WHEN** setup migrates
- **THEN** the named move runs after the migrations before the contraction and before the contraction applies
- **AND** a pending contraction naming no move applies with no move run

#### Scenario: each contraction's move runs at its own place {#deployment/FR-090/S2}
- **GIVEN** two pending contractions, each naming a different move, with an expansion between them
- **WHEN** setup migrates
- **THEN** the first move runs before the first contraction, and the second runs after the expansion and before the second contraction

#### Scenario: a guarded contraction with no named move is refused {#deployment/FR-090/S3}
- **WHEN** a change adds a migration marked as a contraction that raises on the data it finds and names no move
- **THEN** the migration gate fails naming the migration
- **AND** the same migration naming its move passes

#### Scenario: a named move missing from the release stops setup before the contraction {#deployment/FR-090/S4}
- **GIVEN** a pending contraction naming a move module the release does not hold
- **WHEN** setup migrates
- **THEN** setup fails naming the module, and the contraction is not applied

### Requirement: `deployment/FR-092` — each maintenance pass leaves its counts in the journal

Every storage-reclaim pass and every run-history compaction pass SHALL log
one line at info level when it ends, naming the pass and its counts, so a
production reading needs neither tracing nor a database query.

#### Scenario: a reclaim pass logs what it found and reclaimed {#deployment/FR-092/S1}
- **GIVEN** one orphaned store past its grace and one within it
- **WHEN** a reclaim pass runs
- **THEN** one line names the pass with 1 reclaimed and 1 outstanding

#### Scenario: a compaction pass logs what it archived {#deployment/FR-092/S2}
- **GIVEN** two runs idle past the retention window and one that is not
- **WHEN** a compaction pass runs
- **THEN** one line names the pass with 2 runs archived and their event count

### Requirement: `deployment/FR-075` — each host account is named once
Each host account that serves, builds, cuts over or runs the gateway SHALL be named once, in the Ansible inventory, and rendered to `/etc/<product>/accounts.env` on the host; the host scripts (a product's own and `packages/lagrange_host/priv/bin`) SHALL read account names from that file and SHALL NOT restate them.

#### Scenario: a renamed build account reaches every script {#deployment/FR-075/S1}
- **WHEN** the build account's name changes in the inventory and the host converges
- **THEN** the deploy's build, the graders and the release stages run as the new account with no script edited

#### Scenario: a restated name is refused {#deployment/FR-075/S2}
- **WHEN** a host script assigns an account name literally
- **THEN** precommit fails naming the file and line

### Requirement: `deployment/FR-076` — one helper runs a command as a host account
`lagrange-as <account> <command>` SHALL run the command as that account with its own groups and `HOME`, under the pinned toolchain, with mise's state and cache under that `HOME`; the host scripts (a product's own and `packages/lagrange_host/priv/bin`) SHALL switch accounts only through it.

#### Scenario: the build account runs the toolchain {#deployment/FR-076/S1}
- **WHEN** root runs `lagrange-as` for the build account on a host whose toolchain the serving account installed
- **THEN** the command runs under the pinned Elixir and records mise's trust under the build account's home, and no file under another account's home is written

#### Scenario: a raw account switch is refused {#deployment/FR-076/S2}
- **WHEN** a host script calls `setpriv` or `sudo -u`
- **THEN** precommit fails naming the file and line

### Requirement: `deployment/FR-077` — a push deploy converges on the commit it ships
`deploy.sh --push` SHALL check the commit out on the host before it converges the host roles, SHALL stop when the converge fails, and every `git` call the host half makes as root SHALL succeed on a checkout the build account owns.

#### Scenario: the prebuilt set is built from the shipped lock {#deployment/FR-077/S1}
- **WHEN** a push deploy ships a commit that changes the lock of the prebuilt dependency set
- **THEN** the prebuilt set the converge builds is resolved from that commit's lock

#### Scenario: a failed converge stops the deploy {#deployment/FR-077/S2}
- **WHEN** a host role fails during a push deploy's converge
- **THEN** the deploy exits non-zero before building, naming the failed task, and the running release is untouched

### Requirement: `deployment/FR-078` — the host half of a deploy is rehearsed before production
A Molecule scenario SHALL run `deploy.sh --host` as root against a checkout owned by the build account, through the build, on a host converged by the same roles as production.

#### Scenario: an account mismatch fails the rehearsal {#deployment/FR-078/S1}
- **WHEN** a role leaves a path the build needs owned by an account other than the build account
- **THEN** the rehearsal fails at the build step, naming the path

### Requirement: `deployment/FR-086` — each release slot's environment is rendered from one slot table
Each release slot's environment file SHALL be rendered by the host roles from one template and one slot table in the inventory, which names each slot's port base and distribution port; a slot's peer node SHALL be derived from the table, and no slot environment file SHALL be kept in the repository. The test that boots two peers with the slots' `ERL_ZFLAGS` SHALL read the rendered files.

#### Scenario: a slot's ports come from its table row {#deployment/FR-086/S1}
- **WHEN** a slot's port base changes in the slot table and the template is rendered
- **THEN** that slot's file carries the new ports, the other slot's file names it as its peer node, and no other file changes

#### Scenario: a flag erl cannot parse fails the slot nodes test {#deployment/FR-086/S2}
- **WHEN** the template quotes the peer node list in `ERL_ZFLAGS` with single quotes
- **THEN** the slot nodes test fails because a peer refuses to boot or the two do not connect

### Requirement: `deployment/FR-121` — a platform name a host or workspace reads moves with its old value still accepted

A name the platform owns and an operator or a generated application reads SHALL
be neutral, and its old value SHALL stay accepted where it is read. A host name
that is no variable is read until 2026-12-31, and a variable moves under
`deployment/FR-123`. A name held by data that outlives a deploy
(a generated application's source, an old commit, a stored row) is read for as
long as such data exists.

The slot answers `/_lagrange/serving` and `/_axonn/serving`. A hostname's
ownership record is `_<slug>-challenge`, and `_axonn-challenge` still proves it.
A generated application's environment carries `LAGRANGE_DB_*`, `LAGRANGE_AI_*`
and `LAGRANGE_SECRET_KEY_BASE`, each also under its old `AXONN_` name, in
`.lagrange-db.env` and `.lagrange-app.env`. The platform
writes the attempt and generated refs under `refs/lagrange/` and reads
`refs/axonn/generated` as well, and an attempt kept under `refs/axonn/attempts/`
stays there. An application's declaration is `lagrange.yaml` with any entry only
`axonn.yaml` declares, and its plan `.lagrange/plan.json`, else `.axonn/plan.json`.

#### Scenario: a slot answers both serving paths {#deployment/FR-121/S1}
- **WHEN** a probe asks `/_lagrange/serving` or `/_axonn/serving` on a serving node
- **THEN** both answer as serving

#### Scenario: a record at the old challenge label still proves a hostname {#deployment/FR-121/S2}
- **WHEN** a hostname publishes its token at `_axonn-challenge` and nothing at the product's label
- **THEN** the hostname's proof passes

#### Scenario: a generated application reads either name {#deployment/FR-121/S3}
- **WHEN** the platform writes a workspace's database environment
- **THEN** `.lagrange-db.env` sets each variable under both its `LAGRANGE_` and its `AXONN_` name, and a source reading either counts as reading the credential

#### Scenario: a workspace's old env file is sourced and kept current {#deployment/FR-121/S4}
- **WHEN** a workspace holds only `.axonn-db.env`
- **THEN** the platform's command sources it, and the next install writes `.lagrange-db.env` and the old file with the same text, so a release on an older pin still finds its credential

#### Scenario: a workspace's old generated ref keeps its history {#deployment/FR-121/S5}
- **WHEN** a workspace holds `refs/axonn/generated` and no new ref
- **THEN** the next build's parent is that commit and it is written to `refs/lagrange/generated`

#### Scenario: the new database host wins {#deployment/FR-121/S6}
- **WHEN** both `LAGRANGE_DB_HOST` and `AXONN_DB_HOST` are set and differ
- **THEN** tooling connects to `LAGRANGE_DB_HOST`

#### Scenario: a declaration under the old file name is still read {#deployment/FR-121/S7}
- **WHEN** a workspace holds `axonn.yaml`, with or without `lagrange.yaml`
- **THEN** its declaration is reconciled from both, and an entry both declare is read from `lagrange.yaml`

#### Scenario: a repository naming the old schema still resolves {#deployment/FR-121/S8}
- **WHEN** a repository's `openspec/config.yaml` says `schema: axonn`
- **THEN** OpenSpec resolves it through the alias and validates against the shipped schema

### Requirement: `deployment/FR-122` — one variable for each platform setting

Each platform setting SHALL have one environment variable, named `LAGRANGE_*` unless
the ecosystem already names that setting. A product's own variables SHALL be named after
the product and SHALL NOT carry a platform setting. A platform setting SHALL NOT share a
variable with the contract of a generated app. The generated playbook SHALL write exactly
the variables the name table lists.

#### Scenario: the playbook and the table agree {#deployment/FR-122/S1}
- **WHEN** the playbook is generated for a product
- **THEN** each platform variable it writes is in the table, and each required one is written

#### Scenario: the doctor names a stray {#deployment/FR-122/S2}
- **WHEN** a product's host sets a former name for a platform setting
- **THEN** the doctor reports the former name and its replacement

#### Scenario: the tenant cluster stays apart from the platform's database {#deployment/FR-122/S3}
- **WHEN** a host holds both the platform's database and the tenant cluster
- **THEN** the platform connects through its own variables, generated apps through theirs, and neither name resolves to the other's server

### Requirement: `deployment/FR-123` — old names stay only where a deployed app needs them

A package SHALL NOT read an `AXONN_*` variable, except `lagrange_hosting` writing the
persisted contract of apps it already generated. A rename SHALL write the old and new
variable for one deploy, then the old one SHALL leave the playbook. The old-name table
SHALL hold no window row past its date.

#### Scenario: a package reads an old name {#deployment/FR-123/S1}
- **WHEN** a package outside `lagrange_hosting` reads an `AXONN_*` variable
- **THEN** the old-name gate fails and names the file and line

#### Scenario: a deploy over a rename {#deployment/FR-123/S2}
- **WHEN** a product deploys for the first time on a release that renames a variable
- **THEN** the host holds both names during that deploy, and the next playbook holds only the new one

### Requirement: `deployment/FR-099` — host names and variables carry the framework's or the product's name

Every host role variable, host script variable and host-wide file the
framework ships SHALL be named `lagrange_*`, `LAGRANGE_*` or `lagrange-*`,
and every per-product host resource SHALL derive its name from
`lagrange_product`. Until 2026-12-31 an inventory variable under its old
`axonn` name SHALL still be read when its new name is unset, with one
deprecation line naming the new key. A host script SHALL read only the new
name of its variable.

#### Scenario: an inventory under the old names still converges {#deployment/FR-099/S1}
- **WHEN** a generated playbook runs over an inventory that sets `axonn_release_name` and no `lagrange_release_name`
- **THEN** the roles read the product from it and the run prints one line naming `lagrange_release_name` and `mix lagrange.upgrade`

#### Scenario: a second product's host names no other product {#deployment/FR-099/S2}
- **WHEN** the role defaults and templates render for `lagrange_product: reelsberry`
- **THEN** no rendered unit, path, account or variable says `axonn`

#### Scenario: a host script reads no old variable {#deployment/FR-099/S3}
- **WHEN** a host script runs with `AXONN_ROOT` set and `LAGRANGE_ROOT` unset
- **THEN** it does not take its root from the old name

### Requirement: `deployment/FR-147` — an in-place restore refuses while any product's unit serves

`<host>-restore ... --in-place` SHALL refuse while any unit serving a product on the host is not stopped, the slot units `<product>@a` and `<product>@b` and the single unit `<product>` alike, for every product the host carries, and SHALL name that unit. A draining or starting unit counts as running.

#### Scenario: a slot is serving {#deployment/FR-147/S1}
- **WHEN** `demo@a.service`, `shop@b.service` or `demo.service` is active or deactivating and `demo-restore cluster tenants --in-place` runs
- **THEN** it exits 1 naming the unit, and no restore starts

#### Scenario: every unit is stopped {#deployment/FR-147/S2}
- **WHEN** every product's units are inactive or failed and the cluster is stopped
- **THEN** the restore runs

### Requirement: `deployment/FR-196` — the registry role is retired

The host playbook of a product SHALL NOT carry the `registry` role.

#### Scenario: the registry role is gone {#deployment/FR-196/S1}

- **WHEN** a product's host playbook is derived, with or without the hosting extension
- **THEN** `site.yml` names no `registry` role

### Requirement: `deployment/FR-197` — a check says what it proved

`mix host.converge --check` SHALL exit non-zero when a read-back or a role's assertion really failed, or when a refusal stopped the run. It SHALL report a failure that an earlier task's not really running could explain as unproven, and SHALL run on past it. A refusal SHALL stop a check as it stops a converge. The report SHALL name a task, its role and its host, and SHALL hold no task result.

#### Scenario: a read-back that really failed exits non-zero {#deployment/FR-197/S1}

- **WHEN** a check runs and a read-back fails with nothing earlier in its role changed
- **THEN** ansible still reaches the last role, the task exits non-zero, and the report names each such read-back

#### Scenario: a failure after a task that did not run is unproven {#deployment/FR-197/S2}

- **WHEN** a check runs and a task fails after an earlier task of its role would have changed or was skipped, or its read was skipped, or a module failed
- **THEN** the report warns of it as unproven, no value appears, and the task exits 0

#### Scenario: a refusal stops the check {#deployment/FR-197/S3}

- **WHEN** a check reaches a refusal such as a foreign product, a rename conflict or an old secret file name
- **THEN** ansible stops with `failed=1`, later roles do not run, and the task exits non-zero naming it

### Requirement: `deployment/FR-198` — a check names what a converge changes in the release environment

`mix host.converge --check` SHALL report, for each product, every conflict between a variable's old and new names at once, and each name of the host's release environment a converge would change, with what decides it. A conflict SHALL fail the check. Another difference SHALL warn. It SHALL use the converge's template, renames and filter, and SHALL print no value. `mix host.status` SHALL report the product's readiness unit.

#### Scenario: every conflict at once {#deployment/FR-198/S1}

- **WHEN** a host's file holds two groups of names with different values
- **THEN** the converge's filter names both groups together, a check stops on them, no value appears, and the file is unchanged

#### Scenario: what decides each name {#deployment/FR-198/S2}

- **WHEN** a name of the host's file differs from what the template renders
- **THEN** the report names it and whether the secret file, a generated secret or the template wins, or that a converge removes it, and quotes no value

#### Scenario: a value the release reads the same is no difference {#deployment/FR-198/S3}

- **WHEN** a URL differs only in its encoding, or a renamed value is carried over
- **THEN** the report does not name it

#### Scenario: status names readiness {#deployment/FR-198/S4}

- **WHEN** `mix host.status` runs and the product's ready unit is not active
- **THEN** it fails naming that unit and that Caddy stays stopped until the unit is active

### Requirement: `deployment/FR-199` — the name table decides the provisioner role

The host playbook SHALL render the provisioner role a product's name table holds, and SHALL write the variable once. A product SHALL NOT need a host variable for it. A host variable SHALL still outrank it.

#### Scenario: a declared name reaches the release environment {#deployment/FR-199/S1}

- **WHEN** a product declares `provisioner_role` in `names`, with no host variable
- **THEN** its derived playbook renders `LAGRANGE_TENANT_DB_USERNAME` with that name

#### Scenario: a product declaring nothing keeps the default {#deployment/FR-199/S2}

- **WHEN** a product declares no `provisioner_role`
- **THEN** the render is the role's default, and a product without the hosting extension's manifest gains no such key

#### Scenario: one key and a host variable's precedence {#deployment/FR-199/S3}

- **WHEN** a product's own `roles.exs` sets the variable, or its inventory host sets it
- **THEN** `extensions.yml` holds one key with the table's value, and the host variable outranks it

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

### Requirement: `deployment/FR-219` — the host status and the probe name the gateway's state and a missing status reader

`lagrange-status` SHALL print a `gateway` item naming the state of the
unit `lagrange_gateway_unit` names, failing when that unit is not active
or not installed, and `mix host.status` and `mix host.probe` SHALL report
it with the unit's logs as the next step. When the host has no
`lagrange-status`, both tasks SHALL report one failing `lagrange-status`
item that names the reader's path and sends the operator to
`mix host.converge`. A product without hosting SHALL get no gateway item.

#### Scenario: the gateway's state is named, and a down gateway fails {#deployment/FR-219/S1}

- **WHEN** the gateway unit is active, then failed
- **THEN** the reader's `gateway` item is ok naming `active`, then fails naming `failed`
- **AND** `mix host.status` reports the failing item with `mix host.logs` of the unit as its next step

#### Scenario: host.status names a missing lagrange-status {#deployment/FR-219/S2}

- **WHEN** the host answers that `/usr/local/bin/lagrange-status` is not found
- **THEN** `mix host.status` reports a failing `lagrange-status` item naming that path
- **AND** its next step is `mix host.converge`

#### Scenario: host.probe reports the gateway and a missing lagrange-status {#deployment/FR-219/S3}

- **WHEN** the probe runs on a host whose gateway is down, then on one without `lagrange-status`
- **THEN** the probe reports the failing `gateway` item after the sandbox launch
- **AND** on the second host it reports the failing `lagrange-status` item instead

#### Scenario: only a product with hosting names a gateway unit {#deployment/FR-219/S4}

- **WHEN** the host playbook is derived with and without the hosting extension
- **THEN** only the first sets `lagrange_gateway_unit` to `ex-sandbox-gateway.service`

### Requirement: `deployment/FR-220` — the descriptor reader and the host alert count each release slot

`<product>-descriptors` SHALL count, beside the units an extension names,
each of the product's release slot units, `<product>@<slot>.service`,
while it is active. A slot at or above 80% of its soft open-files limit
SHALL fail `mix host.probe`, and the host alert SHALL warn at 50% and turn
critical at 80% for it as it does for an extension's unit.

#### Scenario: the reader counts each release slot {#deployment/FR-220/S1}

- **WHEN** the reader rendered for product `shop` with slots `a` and `b` runs while `shop@a.service` holds 85 of its 100 descriptors and `shop@b.service` is inactive
- **THEN** it fails `descriptors:shop@a.service` naming 85 of 100, reports the extension's unit and leaves out the inactive slot
- **AND** its record for the alert holds `shop@a.service`

#### Scenario: the alert goes critical for a release slot {#deployment/FR-220/S2}

- **WHEN** the record holds a release slot above 80% of its limit for two checks
- **THEN** the host alert sends one critical message naming the slot's unit and its counts

### Requirement: `deployment/FR-213` — a unit's descriptor headroom is watched

The host SHALL count the open descriptors of the main process of each active unit an extension names against that process's soft open-files limit, and report counts only, never an environment or a file's contents. `mix host.probe` SHALL fail when a unit holds 80% of its limit or more and name the unit's logs as the next step. The host alert SHALL warn at 50% and turn critical at 80%. Hosting SHALL name its sandbox gateway, and a product without hosting SHALL name none.

#### Scenario: a unit near its limit fails the probe {#deployment/FR-213/S1}
- **WHEN** `mix host.probe` runs and an active named unit holds 80% or more of its soft limit
- **THEN** it prints `fail descriptors:<unit>` with the open count, the limit and the percentage, and fails naming `mix host.logs <unit>`

#### Scenario: headroom passes and an inactive unit is not counted {#deployment/FR-213/S2}
- **WHEN** the reader runs with one named unit below 80% and another inactive
- **THEN** it prints one `ok` line for the first, none for the second, and exits 0, and its record holds the same counts

#### Scenario: only hosting names the gateway {#deployment/FR-213/S3}
- **WHEN** the playbook is derived for a product that registers hosting, and for one that does not
- **THEN** only the first one's `extensions.yml` sets `lagrange_descriptor_units`, to `ex-sandbox-gateway.service`

#### Scenario: the alert warns before the probe fails {#deployment/FR-213/S4}
- **WHEN** a named unit's count climbs past half its limit, then past 80%, then falls back
- **THEN** the alert sends one warning, one critical escalation and one resolution, and ignores a record older than three minutes

### Requirement: `deployment/FR-235` - any product checks its migrations against the serving release

`lagrange_kernel` SHALL ship `mix lagrange.migrations.check`, which
applies the rules of `deployment/FR-072` and `deployment/FR-090` to each
migration added since `--base` (default: the merge base with `main`), or
to the paths it is given. It SHALL find migrations under
`priv/repo/migrations` of each app of the Mix project unless `--paths`
names others. The migration classifier SHALL live in `lagrange_kernel`,
and the task's code SHALL name no product.

#### Scenario: a product's unmarked drop {#deployment/FR-235/S1}
- **GIVEN** a fixture project `shop` whose new migration under `priv/repo/migrations` removes a column and is not marked `@contraction true`
- **WHEN** the task runs
- **THEN** it fails naming the migration and the operation

#### Scenario: a marked contraction with its move passes {#deployment/FR-235/S2}
- **WHEN** the same migration declares `@contraction true` and `@moves [Shop.Moves.CopyNotes]`
- **THEN** the task passes

#### Scenario: an old migration is not read {#deployment/FR-235/S3}
- **GIVEN** a migration that drops a column and exists at the base
- **WHEN** the task runs with no paths
- **THEN** it passes

### Requirement: `deployment/FR-253` - a clean loop checkout follows its mirror and a failed setup is recorded

For each repository an account's row names, when the account's checkout exists, its `origin` is
the mirror, it is on the row's `branch`, `git status --porcelain` prints nothing and the mirror's
branch is strictly ahead of it, the play SHALL fetch and run `git merge --ff-only` as the account
before it reads the setup state. When the checkout is on another branch, `git status --porcelain
--untracked-files=no` prints nothing, its `HEAD` is an ancestor of the mirror's row branch and any
local branch of that name is too, the play SHALL fetch, switch the checkout to the row's `branch`
as the account (creating it tracking the mirror when missing) and fast-forward it. In any other
state the play SHALL leave the checkout as it is and print a `warning:` naming the account, the
checkout and the reason: detached `HEAD`, another branch, a dirty worktree, ahead of the mirror,
or diverged. When the checkout is on the row's `branch`, `git status --porcelain` prints nothing
and `git cherry` of the mirror's branch against `HEAD` prints no line starting with `+`, the play
SHALL reset it to the mirror's branch with `git reset --keep` as the account. The play SHALL NOT
reset a checkout in any other state and SHALL NOT clean one, and under check mode SHALL NOT fetch,
switch, merge or reset. A `mix lagrange.loop setup`
that exits non-zero SHALL NOT fail the play: the play SHALL print a `warning:` naming the account,
the repository and the last lines of its error, SHALL write no stamp, and SHALL go on with every
other account and repository, so the next converge runs the setup again. `mix host.probe --loop`
SHALL report a clone whose setup stamp is missing, or differs from the digests of the clone's
`mix.lock` and host profile, as a `warn` row.

#### Scenario: a clean checkout behind the mirror fast-forwards {#deployment/FR-253/S1}
- **GIVEN** `dev1`'s clean checkout on `develop`, one commit behind the mirror's `develop`
- **WHEN** the loop play converges
- **THEN** the checkout's `HEAD` is the mirror's `develop`, the play prints no `warning:`, and a second converge changes nothing

#### Scenario: any other checkout stays and is named {#deployment/FR-253/S2}
- **GIVEN** a checkout behind the mirror that holds an uncommitted file, or is on another branch with a local commit the mirror lacks or a modified tracked file, or is on a detached `HEAD`, or has a local commit the mirror lacks, or is ahead of the mirror
- **WHEN** the loop play converges
- **THEN** its `HEAD`, branch and files are unchanged and the play prints a `warning:` naming `dev1`, the checkout and the reason

#### Scenario: check mode moves nothing {#deployment/FR-253/S3}
- **GIVEN** `dev1`'s clean checkout behind the mirror
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's `HEAD` and its remote-tracking refs are unchanged

#### Scenario: a failed setup is recorded and rerun {#deployment/FR-253/S4}
- **GIVEN** `dev1`'s `mix lagrange.loop setup` exits 1 printing an error
- **WHEN** the loop play converges, and then converges again with a working setup
- **THEN** the first converge exits 0 with a `warning:` naming `dev1`, the repository and the error and leaves no stamp, and the second runs the setup again and writes the stamp

#### Scenario: the probe names a stale setup {#deployment/FR-253/S5}
- **GIVEN** a clone with no stamp, and another whose stamp differs from the digests of its `mix.lock` and host profile
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints a `warn` row for each clone, and an `ok` row once the stamp equals the digests

#### Scenario: a clean checkout on another branch is switched to the row's branch {#deployment/FR-253/S6}
- **GIVEN** `dev1`'s checkout on `topic`, whose tracked files are unchanged and whose `HEAD` is an ancestor of the mirror's `develop`, and a row whose branch is `develop`, with and without a local `develop`
- **WHEN** the loop play converges, and then converges again
- **THEN** the checkout is on `develop` at the mirror's `develop`, the play prints no `warning:`, and the second converge changes nothing

#### Scenario: check mode does not switch {#deployment/FR-253/S7}
- **GIVEN** `dev1`'s clean checkout on `topic`, behind the mirror's `develop`
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's branch and `HEAD` are unchanged

#### Scenario: a diverged checkout whose commits the mirror holds by patch moves onto the mirror's branch {#deployment/FR-253/S8}
- **GIVEN** `dev1`'s clean checkout on `develop` with one local commit, and a mirror whose `develop` holds the same change as a different commit plus one more
- **WHEN** the loop play converges, and then converges again
- **THEN** the checkout's `HEAD` is the mirror's `develop`, the play prints no `warning:`, the setup runs once, and the second converge changes nothing; a local commit the mirror lacks by patch keeps the checkout and the play names it as diverged

### Requirement: `deployment/FR-257` - the loop host proves a push with two heavy runs allowed

The `loop_host` play SHALL write `PREPUSH_HEAVY_RUNS` to an account's `~/.config/lagrange/prepush.env` from `lagrange_loop_heavy_runs` (default 2), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_HEAVY_RUNS` set to that value, or to 1 when the file holds none (`testing/FR-935`). The play SHALL write `PREPUSH_KEEP_GOING` from `lagrange_loop_keep_going` (default 1), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_KEEP_GOING` set to that value, or to 1 when the file holds none, so a red does not hide the steps and lanes after it (`testing/FR-1832`); 0 stops the proof at its first red. A run started with `--keep-going`, or with `--nightly`, SHALL start its unit with `GATEHOUSE_KEEP_GOING=1`, and a queued run SHALL keep that option until its unit starts.

#### Scenario: the unit carries the heavy count {#deployment/FR-257/S1}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit
- **THEN** the settings hold `PREPUSH_HEAVY_RUNS=2` and the unit's `mix prepush` runs with `GATEHOUSE_HEAVY_RUNS=2`

#### Scenario: the unit keeps going after a failure {#deployment/FR-257/S2}
- **GIVEN** a repository marked `prepush` whose settings hold `PREPUSH_KEEP_GOING=0`, and a heavy-run queue set
- **WHEN** `lagrange-prepush --keep-going` starts a run that is queued, and later a plain `lagrange-prepush` starts another run
- **THEN** the first run's unit, once admitted, runs with `GATEHOUSE_KEEP_GOING=1`, and the second run's unit runs with `GATEHOUSE_KEEP_GOING=0`

#### Scenario: the unit keeps going by default {#deployment/FR-257/S3}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit, and again on a settings file without `PREPUSH_KEEP_GOING`
- **THEN** the settings hold `PREPUSH_KEEP_GOING=1` and the unit's `mix prepush` runs with `GATEHOUSE_KEEP_GOING=1` both times

#### Scenario: a nightly run keeps going {#deployment/FR-257/S4}
- **GIVEN** settings that hold `PREPUSH_KEEP_GOING=0`
- **WHEN** `lagrange-prepush` starts a run with `--nightly`
- **THEN** its unit runs `mix prepush` and `mix test.tiers` with `GATEHOUSE_KEEP_GOING=1`

### Requirement: `deployment/FR-258` - the loop host proves each landed main and moves green forward on a pass

For the repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-green` and a `post-receive` hook on its mirror. The hook SHALL, for each push of `refs/heads/main` that is not a deletion, start `lagrange-green <mirror> <sha> <lagrange-prepush>` in the background as the prepush account, and SHALL start nothing for another ref. `lagrange-green` SHALL run `lagrange-prepush main <sha>` and wait for it. On a pass it SHALL set `refs/heads/green` to the sha when `green` is absent or an ancestor of the sha, and remove `lagrange-green-failed` from the mirror. On a failure, a refused start, or a `green` that is not an ancestor, it SHALL leave `green` and write `<sha><TAB><log path or reason>` to `lagrange-green-failed`. A loop's checkout of the repository follows the branch its row names; the loops of Lagrange name `green`. A repository not marked `prepush: true` SHALL get no hook.

#### Scenario: the converge installs the helper and the hook {#deployment/FR-258/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-green` and the mirror's `post-receive` hook exist and the hook names `refs/heads/main` and `dev1`, the second converge reports no change, and a repository not marked gets no hook

#### Scenario: a push of main is proved and green follows a pass {#deployment/FR-258/S2}
- **GIVEN** the converged mirror with no `green`
- **WHEN** `main` is pushed to the mirror, and separately another branch is pushed
- **THEN** the push of `main` starts one prepush run that passes and creates `green` at the sha, with no marker, and the other branch starts none

#### Scenario: a failed proof leaves green and names the log {#deployment/FR-258/S3}
- **GIVEN** `mix prepush` fails
- **WHEN** `main` is pushed to the mirror
- **THEN** `green` is unchanged and `lagrange-green-failed` holds the sha and the run's log path; a later pass removes the marker

#### Scenario: green moves forward only {#deployment/FR-258/S4}
- **GIVEN** `green` is an ancestor of the pushed sha, or is not
- **WHEN** the proof passes
- **THEN** `green` moves to the sha in the first case, and in the second stays and the marker says it is not an ancestor

### Requirement: `deployment/FR-262` - the mirror hook records a request and the prepush account proves it

For the repository marked `prepush: true`, the `post-receive` hook of `deployment/FR-258` SHALL, for each push of `refs/heads/main` that is not a deletion, write the pushed sha to `lagrange-green-request` in the mirror in place (an open, a write and a close on the existing path, which fires `PathChanged`), group-writable, and SHALL start no process and call no other account. When the write fails it SHALL write `<sha><TAB>request not written: <reason>` to `lagrange-green-failed` and still exit 0. The loop_host play SHALL install for the prepush account a `systemd --user` `lagrange-green.path` unit with `PathChanged` on the request, enabled, and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>` with the sha read from the request. The play SHALL also install a `lagrange-green.timer` user unit, enabled, that starts `lagrange-green.service` every 10 minutes, so a request the path unit missed is proved from the mirror's `main` tip without another push; a start with nothing to prove SHALL start no proof. A second converge SHALL change nothing. This replaces how `deployment/FR-258` starts `lagrange-green`; the proof itself is unchanged. When `lagrange-prepush` refuses the start because every seat is busy, `lagrange-green` SHALL wait for a running prepush the refusal names and start again from the mirror's current `main` tip; any other refusal SHALL write the marker. A running proof SHALL never be cancelled by `lagrange-green`; it runs to its end and a pass moves `green` to the sha it proved. When a proof ends, `lagrange-green` SHALL read the mirror's `main` and, when that tip is not the sha just proved and has no verdict, prove it next and skip every sha between, without waiting for another request; this holds after a failed proof too, which writes its marker first. After taking the mirror lock, `lagrange-green` SHALL exit 0 without proving when `green` equals or descends from the sha, or `lagrange-green-failed` names the same sha; a different sha SHALL still be proved.

#### Scenario: a push by another user writes the request and starts nothing {#deployment/FR-262/S1}
- **GIVEN** the converged mirror and a pusher who is not the prepush account
- **WHEN** `main` is pushed, and separately another branch
- **THEN** `lagrange-green-request` holds the sha, is group-writable, and no proof process starts, no `green` moves and no marker is written; the other branch writes no request

#### Scenario: a request that cannot be written is recorded {#deployment/FR-262/S2}
- **GIVEN** writing the request fails
- **WHEN** `main` is pushed
- **THEN** the push succeeds, and `lagrange-green-failed` holds the sha and the reason

#### Scenario: the converge installs and enables the units {#deployment/FR-262/S3}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-green.path` watches the mirror's request, `lagrange-green.service` is a oneshot naming the helper, the mirror and the prepush helper, the path unit is linked into `paths.target.wants`, the timer into `timers.target.wants`, and the second converge reports no change

#### Scenario: a push during a running proof is proven after it {#deployment/FR-262/S4}
- **GIVEN** `lagrange-green.service` is running a proof
- **WHEN** a push of `main` rewrites the request to a new sha before the proof ends
- **THEN** the service proves the new sha before it exits, and exits when the request equals the sha it last proved

#### Scenario: a start refused for busy seats waits and starts again {#deployment/FR-262/S5}
- **GIVEN** every seat of the prepush account is busy with a running proof
- **WHEN** `lagrange-green` starts a proof and the start is refused for busy seats
- **THEN** it waits for the running proof, starts again, moves `green` to the tip and writes no marker; a refusal for any other reason writes the marker and waits for nothing

#### Scenario: a main that moves during a running proof {#deployment/FR-262/S6}
- **GIVEN** `lagrange-green` is waiting on a proof of a main sha
- **WHEN** the mirror's `main` becomes a descendant of that sha before the proof ends
- **THEN** the proof is not cancelled, and when it passes `green` moves to that sha

#### Scenario: a sha with a verdict is not proved again {#deployment/FR-262/S7}
- **GIVEN** another account's run already failed a main sha, or moved `green` to or past it
- **WHEN** this account's `lagrange-green` takes the lock for the same sha
- **THEN** it starts no proof, leaves the marker and `green` as they are and exits 0; a newer sha is proved

#### Scenario: after a proof the newest main is proved and the shas between are not {#deployment/FR-262/S8}
- **GIVEN** `main` moved from A through B to C during the proof of A, and C has no verdict
- **WHEN** the proof of A ends
- **THEN** `lagrange-green` proves C in the same run, never proves B, and `green` ends at C

#### Scenario: green moves although main moves faster than a proof {#deployment/FR-262/S9}
- **GIVEN** `main` moves to a new sha before every proof ends, and the proofs are slow
- **WHEN** `lagrange-green` proves for several proofs in a row
- **THEN** `green` moves after each proof and no proof is cancelled

#### Scenario: a failed proof is followed by the newest main {#deployment/FR-262/S10}
- **GIVEN** `main` moved during a proof that then fails, and the new tip has no verdict
- **WHEN** the proof ends
- **THEN** the marker names the failed sha and `lagrange-green` proves the new tip in the same run without another push; when `main` is still the failed sha it proves nothing more and exits 1

#### Scenario: a request the path unit missed is proved by the timer {#deployment/FR-262/S11}
- **GIVEN** `lagrange-green-request` names a main sha that has no verdict and `lagrange-green.path` did not start the service
- **WHEN** `lagrange-green.service` is started again, as `lagrange-green.timer` does
- **THEN** it proves the mirror's `main` tip once and moves `green`; a further start proves nothing, and a start proves nothing when the marker names the tip or there is no request

### Requirement: `deployment/FR-383` - row level security on a table the migration creates is additive

The migration classifier of `deployment/FR-072` SHALL read `ALTER TABLE t ENABLE ROW LEVEL SECURITY`, `ALTER TABLE t FORCE ROW LEVEL SECURITY` and `CREATE POLICY p ON t ...`, each a single literal `execute` statement, as additive when `t` is created by a plain `create table` earlier in the same migration body. The same statements on any other table, and every other row level security statement (`DISABLE`, `NO FORCE`, `DROP POLICY`, `ALTER POLICY`) or a string holding a second statement, SHALL stay unclassifiable.

#### Scenario: security on a table created in the same migration is additive {#deployment/FR-383/S1}
- **GIVEN** a migration whose `up/0` or `change/0` creates `widgets` and then enables and forces row level security on it and creates a policy
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: security on an existing table is not additive {#deployment/FR-383/S2}
- **GIVEN** the same statements on a table the migration did not create, ahead of its create, or after a `create_if_not_exists`
- **WHEN** it is classified
- **THEN** each of those statements is unclassifiable

#### Scenario: removing or relaxing security is not additive {#deployment/FR-383/S3}
- **GIVEN** a migration that creates `widgets` and then disables its security, drops or alters a policy, or runs a second statement in the same string
- **WHEN** it is classified
- **THEN** that statement is unclassifiable

### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole on request

`lagrange-prepush BRANCH SHA SINCE` SHALL run `mix prepush --since SINCE` in
the seat's clone, and without SINCE `mix prepush` as before. `lagrange-green`
(`deployment/FR-258`, `deployment/FR-262`) SHALL pass the current `green`
as SINCE when `green` exists, is an ancestor of the tip it proves, and the
last whole proof recorded in `lagrange-green-full` in the mirror did not
fail. Otherwise it SHALL prove the tip whole, and SHALL prove nothing when
`lagrange-green-full` or `lagrange-green-failed` already names the tip.
Each whole proof SHALL write `<sha><TAB>passed` or `<sha><TAB>failed <log
path>` to `lagrange-green-full`; a failed one SHALL also write
`lagrange-green-failed` and leave `green`, as a failed proof does under
`deployment/FR-258`. The loop_host play SHALL install for the prepush
account a `systemd --user` oneshot `lagrange-green-full.service` that runs
`lagrange-green` for each prepush repository. It SHALL install and enable
`lagrange-green-full.timer` (`Persistent=true`) only when
`lagrange_loop_green_full_schedule` is set; the default SHALL be empty, and
an empty schedule SHALL remove the timer and its link and stop the timer.
A second converge SHALL change nothing.

#### Scenario: a tip green is an ancestor of is proved since green {#deployment/FR-295/S1}
- **GIVEN** a mirror whose `green` is the parent of the tip of `main`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip> <green>`, moves `green` to the tip on a pass, and writes no `lagrange-green-full`; and `lagrange-prepush develop <sha> <since>` runs `mix prepush --since <since>`

#### Scenario: without green the tip is proved whole {#deployment/FR-295/S2}
- **GIVEN** a mirror with no `green`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip>` with no SINCE, writes `<tip><TAB>passed` to `lagrange-green-full`, and moves `green` to the tip

#### Scenario: the nightly request proves a covered tip whole {#deployment/FR-295/S3}
- **GIVEN** a converged loop host with a prepush row and the default schedule
- **WHEN** `lagrange-green-full.service` runs twice, and the play converges with a schedule set, again, and then without it
- **THEN** no timer is written or linked by default, the service proves the tip once, and a second converge changes nothing; a set schedule writes and links the timer and its second converge changes nothing; the empty schedule removes the timer and its link and keeps the service

#### Scenario: a failed whole proof marks main red and keeps the next proof whole {#deployment/FR-295/S4}
- **GIVEN** a mirror whose `green` is the tip and a nightly request, and a prepush that fails
- **WHEN** `lagrange-green` runs, and runs again after `main` moves and the prepush passes
- **THEN** the first run writes `<tip><TAB>failed <log>` to `lagrange-green-full` and the log to `lagrange-green-failed`, leaves `green` and exits 1; the second proves the new tip whole, writes `passed`, moves `green` and removes the marker

### Requirement: `deployment/FR-288` — package roles name no product's old units

No package role, scenario or test SHALL name a product's pre-rename unit or link. A product that needs its own old names removed SHALL do so in a product role, once, recorded by a marker it writes.

#### Scenario: the old-name rows are gone {#deployment/FR-288/S1}
- **GIVEN** `ops/baselines/old_names.tsv`
- **WHEN** it is read
- **THEN** no row names a file under `packages/lagrange_host/priv/ansible/roles/` with the reason "the old-name links and units a converge removes"

### Requirement: `deployment/FR-351` - a linked script runs from its install

Where the `toolchain` role links the pinned executables into its link directory (`deployment/FR-248`), an executable that is a regular file starting with `#!` SHALL get a two-line wrapper there instead, `#!/bin/sh` then `exec '<install path>' "$@"`, with mode 0755; a binary or a link SHALL keep the link. A wrapper or a link to another file SHALL be replaced without writing through a link, and a second converge SHALL change nothing. The read-back SHALL, as each link account under an environment holding only `HOME` and `PATH`, resolve each executable through its link or wrapper to its install, and run `node`, `npm`, `npx`, `elixir` and `mix` with `--version` and `erl` with `-noshell -eval 'halt().'` where the installs carry them, failing the converge naming the account and the executable when one exits non-zero.

#### Scenario: a script that finds its files by its own directory runs from the link directory {#deployment/FR-351/S1}
- **GIVEN** a node install whose `bin/npm` is a script that reads `$(dirname "$0")/../lib/npm-cli`, and a link directory where an earlier converge linked it
- **WHEN** the role converges, then converges again
- **THEN** `npm --version` run from the link directory under an empty environment exits 0, the install's `bin/npm` is unchanged, and the second run reports `changed=0`

#### Scenario: an executable that cannot run fails the converge {#deployment/FR-351/S2}
- **GIVEN** a converged link directory whose node install has lost `lib/npm-cli`
- **WHEN** the role converges
- **THEN** the converge fails naming the account and `npm`

### Requirement: `deployment/FR-226` — a package scenario rehearses from the platform checkout

`lagrange_host` SHALL ship a demo product root. `mix host.rehearse NAME` run in a directory without `ops/host.exs` SHALL load that root and run `NAME` as a scenario when a package keeps one by that name. A name that is no scenario SHALL be rehearsed as a fixture, as before. A directory with `ops/host.exs` SHALL keep its own root.

#### Scenario: a package scenario from the Lagrange checkout {#deployment/FR-226/S1}
- **GIVEN** the Lagrange checkout, with no `ops/host.exs` at its root
- **WHEN** `mix host.rehearse cohost` runs
- **THEN** it runs the package's `cohost` scenario against the demo root

#### Scenario: a fixture name {#deployment/FR-226/S2}
- **GIVEN** the Lagrange checkout
- **WHEN** `mix host.rehearse` runs with a fixture's name that is no scenario
- **THEN** it rehearses that fixture as before

#### Scenario: a product root {#deployment/FR-226/S3}
- **GIVEN** a product checkout with `ops/host.exs` and a scenario of its own named `cohost`
- **WHEN** `mix host.rehearse cohost` runs there
- **THEN** it runs the product's scenario against the product's root

### Requirement: `deployment/FR-202` — a host owner writes the machine and a guest writes only its own names

An inventory with `lagrange_host_guests` SHALL make its product the host owner. As the last step of its converge, the owner SHALL atomically write the ledger `/etc/lagrange/host.json` with the owner's name, the host contract and each product's slots, port mapper port and connections, so that a row means the machine is ready for that product. An inventory with `lagrange_host_owner` SHALL make its product a guest, which reads the ledger before any change and refuses when the ledger is missing, names another owner, has no row for it, or holds other slots. A guest's converge SHALL write only paths named for its product. The owner SHALL be the only writer of AppArmor profiles that attach to a shared binary, and it SHALL refuse when more than one profile attaches to `/usr/bin/unshare`. Only one converge SHALL run on a host with either variable, and a second SHALL refuse at once naming the holder. An inventory with neither variable SHALL write no ledger, take no lock and write the same files as before.

#### Scenario: the owner prepares the machine before the guest runs {#deployment/FR-202/S1}

- **WHEN** `demo`'s inventory lists the guest `shop` and `demo` converges
- **THEN** the ledger names `demo` as owner and holds only the contract and `shop`'s and `demo`'s slots, port mapper ports and connections
- **AND** `shop`'s account, subordinate ids, slice limits, firewall rows and site exist before `shop` has run

#### Scenario: a guest's converge leaves the machine as it found it {#deployment/FR-202/S2}

- **WHEN** `shop` converges as a guest of `demo`
- **THEN** `/etc`, `/usr/local/bin`, `/usr/local/sbin`, `/opt/pipx`, the stamps under `/var/lib/garage`, the installed package list, the firewall ruleset and the loaded profile list differ from before only in paths named for `shop`

#### Scenario: a guest with no ledger refuses {#deployment/FR-202/S3}

- **WHEN** `shop` converges as a guest on a host with no ledger
- **THEN** the converge stops before any change and names the owner's converge as the next step

#### Scenario: a guest the ledger does not match refuses {#deployment/FR-202/S4}

- **WHEN** the ledger has no row for `shop`, or its row holds other slots than `shop`'s inventory, or it names another owner
- **THEN** `shop`'s converge stops before any change and names the difference

#### Scenario: a second owner refuses {#deployment/FR-202/S5}

- **WHEN** `shop`'s inventory lists a guest on a host whose ledger names `demo` as owner
- **THEN** `shop`'s converge stops before any change and names `demo`

#### Scenario: an owner with a guest does not retire {#deployment/FR-202/S6}

- **WHEN** `lagrange_products_removed` names the owner while the ledger holds a guest
- **THEN** the converge stops before any change and names the guest

#### Scenario: a product the ledger does not name stops a guest {#deployment/FR-202/S7}

- **WHEN** a host carries the marker of `ghost`, and neither the guest's inventory nor the ledger names it
- **THEN** the guest's converge stops before any change and names `ghost`

#### Scenario: a host with neither variable stays as it was {#deployment/FR-202/S8}

- **WHEN** an inventory sets neither `lagrange_host_guests` nor `lagrange_host_owner`
- **THEN** the converge writes no ledger, takes no lock, and writes no slice ceiling and no database connection limit

#### Scenario: an owner that lost a guest's row stops {#deployment/FR-202/S9}

- **WHEN** the host carries `shop`'s marker and `demo`'s inventory has no row for `shop` and does not name it in `lagrange_products_removed`
- **THEN** `demo`'s converge stops before any change and names `shop`, even though the ledger on disk holds `shop`

#### Scenario: a guest removes nothing {#deployment/FR-202/S10}

- **WHEN** a guest's inventory names any product in `lagrange_products_removed`
- **THEN** its converge stops before any change and names the owner's inventory as the place for it

#### Scenario: an owner that fails midway publishes nothing new {#deployment/FR-202/S11}

- **WHEN** `demo`'s converge adding `shop`'s row fails before its last step
- **THEN** the ledger holds what it held before, and `shop`'s converge refuses naming the missing row

#### Scenario: a second converge refuses at once {#deployment/FR-202/S12}

- **WHEN** a converge of either product is running and another starts
- **THEN** the second stops before any change and names the holder
- **AND** after a run that died without releasing, the lock expires within two hours

#### Scenario: a guest loads no profile on a shared binary {#deployment/FR-202/S13}

- **WHEN** `shop` converges as a guest
- **THEN** it writes no profile under `/etc/apparmor.d`, and `unshare --user --map-auto --map-root-user setpriv --reuid=1000 --regid=1000 --clear-groups id -u` as `shop`'s account prints `1000`

#### Scenario: two profiles on one binary refuse {#deployment/FR-202/S14}

- **WHEN** the owner's read-back finds more than one profile under `/etc/apparmor.d` attaching to `/usr/bin/unshare`
- **THEN** its converge fails naming each file

#### Scenario: a guest's machine tools are the owner's {#deployment/FR-202/S15}

- **WHEN** `shop`'s pin names other mise and `ansible-core` versions than are installed
- **THEN** `shop`'s converge installs neither, prints the differences as a notice, and refuses only when the binary is absent

### Requirement: `deployment/FR-203` — the owner alone writes and reloads the edge

The owner's converge SHALL write every product's site file from the `caddy_site` of that product's row, for its own products and its guests, and SHALL validate the result before it reloads Caddy. A guest SHALL NOT write under `/etc/caddy` or reload Caddy, and its accounts SHALL NOT join the `caddy` group. With guests listed, the owner's readiness SHALL NOT delay, stop or prevent Caddy's start or reload.

#### Scenario: a guest's site loads without a restart {#deployment/FR-203/S1}

- **WHEN** `demo` converges with `shop`'s row and `shop` then serves
- **THEN** `shop`'s host name answers through Caddy, `demo`'s still does, and Caddy's main process is the same one

#### Scenario: an invalid site does not reach the edge {#deployment/FR-203/S2}

- **WHEN** the `caddy_site` of `shop`'s row fails `caddy validate`
- **THEN** `demo`'s converge fails naming the file before any reload, and Caddy keeps serving what it had

#### Scenario: a guest holds no edge administration {#deployment/FR-203/S3}

- **WHEN** `shop`'s accounts open Caddy's admin socket or ask sudo to reload `caddy.service`
- **THEN** both are refused, and no account of `shop` is in the `caddy` group

#### Scenario: a hung owner does not take the guest's site down {#deployment/FR-203/S4}

- **WHEN** `demo`'s slots accept connections and never answer, and Caddy restarts
- **THEN** Caddy starts without waiting for `demo`, `shop`'s host name answers, and `demo`'s answers 502

#### Scenario: a Caddy package change does not wait for the owner {#deployment/FR-203/S5}

- **WHEN** `demo`'s pin moves the Caddy package while `demo` is not ready
- **THEN** Caddy runs again by the end of `demo`'s converge and `shop`'s host name answers

### Requirement: `deployment/FR-204` — a guest uses the owner's cluster through its own roles

A guest SHALL connect to the owner's platform cluster over loopback TCP with its own password, as `<product>_app`, `<product>_app_migrator` and `<product>_app_system` on `<product>_prod`. Its converge SHALL create those through the local `postgres` account and SHALL NOT write the cluster's configuration or restart it. One product's roles SHALL NOT connect to the other's database. A guest SHALL NOT use the pooler, and a guest that registers the tenants cluster or the pooler SHALL be refused before any change.

#### Scenario: neither product connects to the other's database {#deployment/FR-204/S1}

- **WHEN** each of `demo`'s and `shop`'s three roles connects to each product's database, with its own password over TCP and through the socket
- **THEN** only a product's own roles connect to its own database

#### Scenario: a guest's converge leaves the cluster running {#deployment/FR-204/S2}

- **WHEN** `shop` converges as a guest
- **THEN** its database and roles exist, the cluster's configuration directory has no file for `shop`, and the postmaster's process id is the same

#### Scenario: a guest's release has no pooler settings {#deployment/FR-204/S3}

- **WHEN** `shop`'s release environment is written
- **THEN** `DATABASE_URL` names loopback at the platform port, no pooler variable is set, and `/run/shop-db` does not exist

#### Scenario: a guest asking for the sandbox databases refuses {#deployment/FR-204/S4}

- **WHEN** a guest's inventory sets `lagrange_tenant_pool_port` or lists a tenants cluster
- **THEN** its converge stops before any change and names the setting

### Requirement: `deployment/FR-206` — each product keeps its own port mapper and no port is claimed twice

On a host with an owner and a guest, each product SHALL run its own port mapper on the `epmd_port` of its row, default 4369, and its slots SHALL register there. Products sharing one port mapper port SHALL share one firewall rule, and each other port mapper SHALL have its own, so that the firewall drops a connection to a product's port mapper or dist ports from any account that does not own them. A product's cookie SHALL be its own. `mix host.converge` SHALL refuse, before any change, any port an owner and a guest both claim, or a product claims from the machine, across each slot's range, dist port and port mapper, naming both claimants and the port. A guest's converge SHALL repeat the check against the ledger's ports. A converge SHALL only replace a non-loopback port mapper of its own product.

#### Scenario: a release registers on its own port mapper {#deployment/FR-206/S1}

- **WHEN** `demo`'s and `shop`'s nodes run
- **THEN** each port mapper, read as its product's account, lists only its own product's node names

#### Scenario: restarting one port mapper leaves the other {#deployment/FR-206/S2}

- **WHEN** `demo`'s port mapper restarts
- **THEN** `shop`'s node stays registered and `shop`'s port mapper keeps its process id

#### Scenario: another account cannot reach a product's distribution {#deployment/FR-206/S3}

- **WHEN** `shop`'s account connects to `demo`'s port mapper or dist port, and `demo`'s account connects to `demo`'s
- **THEN** only `demo`'s connection is accepted

#### Scenario: another product's cookie does not join {#deployment/FR-206/S4}

- **WHEN** a node run as `demo`'s account with `shop`'s cookie pings `demo`'s node
- **THEN** the ping fails

#### Scenario: any shared port refuses {#deployment/FR-206/S5}

- **WHEN** any two claims in the inventory and its guest rows land on one port, including a value inside a slot's range, a default slot table and a machine reserved port
- **THEN** `mix host.converge` stops before any change and names both claimants and the port

#### Scenario: claims that do not overlap pass {#deployment/FR-206/S6}

- **WHEN** no two claims land on one port
- **THEN** the check passes

#### Scenario: replacing a wide port mapper leaves the other product's alone {#deployment/FR-206/S7}

- **WHEN** `shop`'s port mapper listens beyond loopback and `shop` converges
- **THEN** `shop`'s is replaced and `demo`'s keeps its process id

#### Scenario: a release's remote call finds its own node {#deployment/FR-206/S8}

- **WHEN** a stand-in release on a non-default port mapper port runs `rpc` from its own account
- **THEN** the call reaches that product's node

#### Scenario: one inventory's firewall keeps its form {#deployment/FR-206/S9}

- **WHEN** one inventory lists two products with no `epmd_port`
- **THEN** the rendered firewall holds the same bytes as before, with one rule naming both accounts

#### Scenario: a guest's check sees the other side {#deployment/FR-206/S10}

- **WHEN** a guest's row in its own inventory claims a port another product holds in the ledger
- **THEN** its converge stops before any change and names both claimants and the port

### Requirement: `deployment/FR-209` — adding a guest leaves the owner serving

Adding a guest SHALL NOT interrupt the owner's serving, at any step from the owner's converge with the guest's row to the guest's first deploy and its later cutovers. No step of that sequence SHALL restart the owner's slots, the database cluster, Caddy or Garage. A guest's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names.

#### Scenario: the owner answers through every step {#deployment/FR-209/S1}

- **WHEN** the steps run in order, including a deploy cutover of `shop`, with a probe of the owner's host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: nothing the owner runs on restarts {#deployment/FR-209/S2}

- **WHEN** the steps have run
- **THEN** the main process ids of the owner's slots, Postgres, Caddy and Garage are those from before the first step

#### Scenario: a guest's first converge stops at the missing release {#deployment/FR-209/S3}

- **WHEN** `shop` converges before any release is installed
- **THEN** it fails naming the missing release and the next step, and after `mix host.deploy --no-start` the next converge completes

#### Scenario: both converges settle {#deployment/FR-209/S5}

- **WHEN** each product converges a second time
- **THEN** neither reports a change

#### Scenario: a guest deploys under its own tools {#deployment/FR-209/S7}

- **WHEN** `shop` runs `mix host.deploy` and then `mix host.status`
- **THEN** the build ran under `shop`'s helper and Erlang, with no client setting naming the helper, and the status reports `shop`

### Requirement: `deployment/FR-319` - the cutover account may start each slot's sandbox probe

The cutover account's sudoers file SHALL grant `systemctl start <product>-probe@<slot>.service` for each release slot, because `release.sh` starts that unit through `sudo -n` before it switches slots.

#### Scenario: the probe of each slot is granted {#deployment/FR-319/S1}
- **GIVEN** the cutover sudoers file rendered for a product
- **WHEN** it is read
- **THEN** it grants `/usr/bin/systemctl start <product>-probe@a.service` and `/usr/bin/systemctl start <product>-probe@b.service`

### Requirement: `deployment/FR-320` - a check converge enables no drift unit it has not installed

Under `--check`, the `drift` role SHALL report a drift service, timer or path unit missing from `/etc/systemd/system` as changed, and SHALL skip enabling and starting a timer or path unit whose file is absent, because systemd cannot enable a unit it does not have and the check run installs nothing.

#### Scenario: a host without the drift units passes the check {#deployment/FR-320/S1}
- **GIVEN** a host whose systemd has no drift unit
- **WHEN** the drift role's units run under `--check`
- **THEN** the play exits 0, reports the path unit as changed, and never asks systemd to enable a unit it cannot find

### Requirement: `deployment/FR-333` - a product that lists its own tenants runs the host play and its tenant play

A product's inventory that lists `lagrange_tenants` and sets no `lagrange_host` SHALL select the host play and then the tenant play, as a product alone on a machine does. Only a host repo (`kind: :host`) listing `lagrange_tenants` SHALL select the host play alone, because it has no release to converge.

#### Scenario: a product listing itself as a tenant converges itself {#deployment/FR-333/S1}
- **GIVEN** a product declaration whose inventory lists itself in `lagrange_tenants`
- **WHEN** its plays are selected
- **THEN** they are the host play and then the tenant play, and a host repo listing tenants still selects the host play alone

### Requirement: `deployment/FR-311` - a deploy requests the published hosts after its cutover

After the health item `mix host.deploy` SHALL request over HTTPS the `published_sample` of `ops/host.exs` (`:all` by default, else a positive count; anything else is refused when the file loads) of the attached hostnames whose environment's latest deployment went live, at most three at once. The platform's starting page, a `503` carrying `Retry-After` or the `Starting…` title, another 5xx and a missing answer SHALL be retried until the wait (120 s) ends. A host that by then answers anything but 2xx, the starting page or the not-published page SHALL fail the deploy after its cutover, naming the host and `mix host.sites`, and so SHALL a probe that raises; the fault page, a 3xx and a 4xx fail at once. The not-published page from a host in that set SHALL warn, naming it. A release without the hosting extension is not probed.

#### Scenario: only attached hosts of environments whose latest deployment went live are listed {#deployment/FR-311/S1}
- **GIVEN** an environment whose latest deployment is live with one attached and one released hostname, one whose latest failed after an earlier live one, and one never deployed
- **WHEN** `Lagrange.Hosting.PublishedHosts.hostnames/0` reads
- **THEN** only the first environment's attached hostname is listed

#### Scenario: a published host not answering 2xx fails the deploy {#deployment/FR-311/S2}
- **GIVEN** a cutover after which one published host answers 502 until the wait ends, no answer, the fault page, a 3xx or a 4xx, or the probe raises
- **WHEN** the deploy requests it
- **THEN** the deploy exits 3 with `fail published:HOST` and the next step `mix host.sites`, after one request for the fault page, the 3xx and the 4xx

#### Scenario: the starting page is waited through and the not-published page warns {#deployment/FR-311/S3}
- **GIVEN** a host that answers the starting page twice, with or without `Retry-After`, and then 200, and one that answers the not-published page
- **WHEN** the deploy requests them
- **THEN** the deploy passes with `warn published:HOST` for the second and a summary counting one 2xx answer

#### Scenario: the sample bounds the requests {#deployment/FR-311/S4}
- **GIVEN** `published_sample: 1` and four published hosts, or a `published_sample` of `0` or `"3"`
- **WHEN** the deploy requests them, or loads `ops/host.exs`
- **THEN** it makes one request, or refuses the file naming the value

### Requirement: `deployment/FR-312` - a deploy refuses a HEAD the default branch lacks

`mix host.deploy` SHALL fetch the default branch of the remote that `deploy_remote` in `ops/host.exs` names, `origin`
when it names none. It SHALL take that branch from `REMOTE/HEAD`, or else from the branch
`git ls-remote --symref REMOTE HEAD` names. Before any push, it SHALL refuse a HEAD that branch does not contain,
naming the HEAD, the remote, the branch and the fix; `--allow-unmerged` SHALL deploy it anyway. An unknown default
branch or a failed fetch SHALL refuse, naming why. A checkout without that remote, and `--dry-run`, are not checked.

#### Scenario: an unmerged HEAD is refused {#deployment/FR-312/S1}
- **GIVEN** a checkout whose HEAD is one ahead of the default branch of its deploy remote, which `REMOTE/HEAD` or
  `ls-remote` names, or whose default branch is unknown, or whose fetch fails
- **WHEN** `mix host.deploy` runs
- **THEN** it raises naming the HEAD, the remote, the branch, merging and pushing, and `--allow-unmerged`, or naming why

#### Scenario: the flag, a merged HEAD, no origin or a dry run deploys {#deployment/FR-312/S2}
- **GIVEN** the same checkout
- **WHEN** `mix host.deploy --allow-unmerged` runs, HEAD is pushed to the deploy remote's default branch first, detached
  or not, the remote is removed, or `--dry-run` is passed
- **THEN** the deploy runs

#### Scenario: the deploy remote names the checked remote {#deployment/FR-312/S3}
- **GIVEN** `ops/host.exs` with `deploy_remote: "ci"` and a HEAD merged into `ci`'s default branch but not `origin`'s
- **WHEN** `mix host.deploy` runs
- **THEN** the deploy runs; with `deploy_remote` unset it is refused naming `origin`

### Requirement: `deployment/FR-313` - `mix host.eval` evaluates code in the serving release

`mix host.eval FILE.exs` and `mix host.eval -e EXPRESSION` SHALL run `priv/bin/host-eval.sh` on the host as root with `LAGRANGE_PRODUCT` set, sending the code on its standard input and never in an argument list; the script SHALL have the serving slot's node, as the serving account with the slot's environment, read and evaluate it, as `host-health.sh` asks. A failing evaluation SHALL exit 1.

#### Scenario: the file's code reaches host-eval.sh on stdin {#deployment/FR-313/S1}
- **GIVEN** a product and an `.exs` file
- **WHEN** `mix host.eval FILE` runs, or `--dry-run`
- **THEN** it runs the `sudo -n env LAGRANGE_PRODUCT=… host-eval.sh` command with the code on stdin, and the dry run prints that command without the code

#### Scenario: the exit status is the evaluation's {#deployment/FR-313/S2}
- **GIVEN** a host whose evaluation exits 0, then 1
- **WHEN** `mix host.eval` runs
- **THEN** it reports `ok eval FILE`, then raises naming the exit status

### Requirement: `deployment/FR-314` - `mix host.sites` requests and wakes the published sites

`mix host.sites` SHALL list the published hostnames from the serving release, warning for each listed line that is no hostname, request them as `FR-311` does, `--batch` (1 to 4, default 3) at a time, and print one `published:HOST` item each; an answer `FR-311` fails SHALL exit 1. With `--wake` it SHALL ask the release to start each failed sandbox of a batch before requesting any host of it, and a wake that fails SHALL be a failing `wake` item.

#### Scenario: each host's answer is reported {#deployment/FR-314/S1}
- **GIVEN** two published hosts answering 200 and 502, a listing with a line that is no hostname, an empty listing, or `--batch 0`
- **WHEN** `mix host.sites` runs
- **THEN** it prints `ok published:A answered 200` and `fail published:B answered 502` and exits 1, warns naming the line, requests nothing, or refuses the batch

#### Scenario: --wake starts each batch's failed sandboxes first {#deployment/FR-314/S2}
- **GIVEN** four published hosts
- **WHEN** `mix host.sites --wake --batch 3` runs
- **THEN** it evaluates the wake on the host twice, for the first three hosts and then the fourth, each before any of its hosts is requested, and a wake that exits 1 fails the run

### Requirement: `deployment/FR-423` - a nightly runs the tiers only where the product defines them

A `--nightly` run of `lagrange-prepush` SHALL run `mix test.tiers` after `mix
prepush` only when `mix help test.tiers` exits 0 in the seat clone. Otherwise
it SHALL write `tiers: none defined` to the run's log and the note of its
verdict row, and the run SHALL exit with the exit of `mix prepush`.

#### Scenario: a product without tiers is green on a green tree {#deployment/FR-423/S1}
- **GIVEN** a product whose `mix help test.tiers` exits 1 and whose `mix prepush` exits 0
- **WHEN** `lagrange-prepush REPO main SHA --nightly` runs
- **THEN** the run exits 0, runs no `mix test.tiers`, and its log holds `tiers: none defined`

#### Scenario: a product with tiers runs them {#deployment/FR-423/S2}
- **GIVEN** a product whose `mix help test.tiers` exits 0 and whose `mix test.tiers` exits 1
- **WHEN** the same nightly runs
- **THEN** `mix test.tiers` runs after `mix prepush` and the run exits 1

### Requirement: `deployment/FR-424` - the pinned browser is a command on every turn account's PATH

`lagrange-browser` SHALL link the full chromium of the pinned Playwright
revision as `chromium` in `ACCOUNT_HOME/.local/bin`, for the loop owner and
each pool user that runs turns, run as that account, and SHALL print
`failed:` with exit 1 when the linked binary does not run `--version`. The
loop and gate units SHALL carry `ACCOUNT_HOME/.local/bin` on their PATH.

#### Scenario: the link is written {#deployment/FR-424/S1}
- **GIVEN** a complete pinned chromium in the account's cache and no `~/.local/bin/chromium`
- **WHEN** `lagrange-browser` runs for that account
- **THEN** `~/.local/bin/chromium` links to the pinned binary and `chromium --version` exits 0

#### Scenario: a broken binary is named {#deployment/FR-424/S2}
- **GIVEN** a pinned chromium whose `--version` exits non-zero
- **WHEN** `lagrange-browser` runs
- **THEN** it prints `failed:` naming the binary and exits 1

#### Scenario: a pool user gets its own {#deployment/FR-424/S3}
- **GIVEN** a pool user that runs turns and has no browser cache
- **WHEN** the role converges
- **THEN** that user's cache holds the pinned browsers and its `~/.local/bin/chromium` runs

### Requirement: `deployment/FR-390` - a one-off release command starts the app offline and AshOban accepts it

`LagrangeApp.Release.start_offline/2` SHALL load the product's OTP application, and unless it is already started, set Oban to `testing: :manual` and the endpoint to `server: false`, merged over the product's own settings, before it starts the application and its dependencies. It SHALL NOT set Oban `plugins: false` or `queues: false`. The start SHALL succeed for a product whose AshOban triggers or scheduled actions need a cron, SHALL run no queue, plugin, cron or leader election, and SHALL leave inserted jobs in the database for a running node.

#### Scenario: a product with an AshOban cron starts offline {#deployment/FR-390/S1}
- **GIVEN** a fixture product with an AshOban scheduled action and the production Oban settings
- **WHEN** `start_offline/2` runs
- **THEN** it returns `{:ok, started}` and `Oban.config().testing` is `:manual`

#### Scenario: no job runs during a command {#deployment/FR-390/S2}
- **GIVEN** the started fixture of S1 and an inserted job on a queue the product configures
- **WHEN** the command ends
- **THEN** the job is still `available` in `oban_jobs`

#### Scenario: the endpoint does not take the port {#deployment/FR-390/S3}
- **GIVEN** `PHX_SERVER` set and the port taken by another process
- **WHEN** `start_offline/2` runs
- **THEN** it starts and the other process keeps the port

#### Scenario: plugins false is the known failure {#deployment/FR-390/S4}
- **GIVEN** the fixture of S1 with Oban `plugins: false`
- **WHEN** the application starts
- **THEN** AshOban raises that cron is not configured, so a kit that set `plugins: false` fails this scenario

### Requirement: `deployment/FR-391` - the pending-migrations count reads and never writes

`LagrangeApp.Release.pending_migrations/1` SHALL return the sorted versions of the migration files of the repo's migration paths that `schema_migrations` does not list, using one `select` on `schema_migrations`. It SHALL NOT call `Ecto.Migrator.migrations/1` or `/2`, SHALL NOT create or alter any table, and SHALL work for a database role without the right to create tables. When `schema_migrations` does not exist it SHALL return every version.

#### Scenario: an unprivileged role counts {#deployment/FR-391/S1}
- **GIVEN** a database role with `select` and no `create` right, and one unapplied migration file
- **WHEN** `pending_migrations/1` runs
- **THEN** it returns that version and the role has created nothing

#### Scenario: all applied is empty {#deployment/FR-391/S2}
- **GIVEN** every migration file applied
- **WHEN** `pending_migrations/1` runs
- **THEN** it returns `[]`

#### Scenario: no version table is every version {#deployment/FR-391/S3}
- **GIVEN** an empty database
- **WHEN** `pending_migrations/1` runs
- **THEN** it returns every migration version and creates no table

### Requirement: `deployment/FR-392` - the health contract answers 200 only on a database that is ready

`LagrangeApp.Health.check/1` SHALL return `{200, body}` only when the repo answers a query and `pending_migrations/1` is `[]`, with `body.status` `"ok"`. Otherwise it SHALL return `{503, body}` with `body.status` `"error"` and `body.reason` one of `"database_unreachable"`, `"migrations_pending"` or `"migrations_unknown"`, the last when the count itself fails; `migrations_pending` SHALL add `body.pending`, the number of versions. `LagrangeApp.Health.Plug` SHALL send that answer as JSON with a product version header the product names. The contract is the handler that `deployment/FR-387` requires of a served product, and the function SHALL be callable from the `serve.pending` expression without a web request.

#### Scenario: a ready database is 200 {#deployment/FR-392/S1}
- **GIVEN** a migrated database
- **WHEN** `check/1` runs
- **THEN** it returns `{200, %{status: "ok"}}`

#### Scenario: an empty database is 503 with a reason {#deployment/FR-392/S2}
- **GIVEN** the empty database of 2026-11-13, with no tables
- **WHEN** `check/1` runs
- **THEN** it returns `{503, %{status: "error", reason: "migrations_pending", pending: n}}` with `n` above 0

#### Scenario: an unreachable database is 503 {#deployment/FR-392/S3}
- **GIVEN** a repo whose connection is refused
- **WHEN** the plug answers a request
- **THEN** the status is 503 and the body reason is `database_unreachable`

#### Scenario: a failing count is 503, not a crash {#deployment/FR-392/S4}
- **GIVEN** a repo that answers a query but whose count raises
- **WHEN** `check/1` runs
- **THEN** it returns 503 with reason `migrations_unknown`

### Requirement: `deployment/FR-414` - a converge of a converged host reports no change

A `mix host.converge` of a loop host that the previous converge left in the
declared state, with no edit of the declaration between them, SHALL report
`changed=0`. In the `loop_host` role the retire task SHALL count a unit of a
retired account only when it is enabled by a link or active, never when it
is static; the plugin task SHALL report a change only when the recorded
marketplace or plugin entry differs after its `claude plugin` call; and the
sharing task SHALL treat an entry as unshared only when its group is not the loop group, its group lacks a bit its owner has, or it is a directory without set-group-ID, so a read-only entry that its group can read is shared, and SHALL report every repair as a change.

#### Scenario: a retired account with a static unit is not retired again {#deployment/FR-414/S1}
- **GIVEN** a retired account whose `lagrange-green.service` is static and whose other units are disabled and stopped
- **WHEN** the loop play converges
- **THEN** the retire task reports `ok`, and no `systemctl disable` or `stop` runs

#### Scenario: an update that moves nothing is not a change {#deployment/FR-414/S2}
- **GIVEN** an installed plugin recorded at a commit other than the checkout's, and a `claude plugin update` that leaves the record as it was
- **WHEN** the loop play converges
- **THEN** the plugin task reports `ok`

#### Scenario: a read-only entry is shared and a missing owner bit is a change {#deployment/FR-414/S3}
- **GIVEN** a converged host with shared checkouts, a file of mode `0444` owned by the account below the checkout, then a file of mode `0644` owned by the account
- **WHEN** the loop play converges after each
- **THEN** the `0444` file stays `0444` and the sharing task reports `ok`, the `0644` file becomes `0664` and the sharing task reports `changed`

### Requirement: `deployment/FR-1517` — a repository's running gates are cancelled by one call

`lagrange-lane-gate REPO cancel`, with no run id, SHALL end every gate of REPO running on the host: it SHALL cancel the heavy tickets the held seats' logs name as queued, tell each held seat's entry to stop so that its client ends with the line `lane-gate: cancelled` and a non-zero exit, stop the seat and `gatehouse-heavy-*` units still active, print `lane-gate: stopped UNIT` for each, and exit 0. With nothing running it SHALL print `lane-gate: nothing to cancel` and exit 0.

#### Scenario: a running gate is cancelled {#deployment/FR-1517/S1}
- **WHEN** a client waits on a seat's gate and `lagrange-lane-gate REPO cancel` runs
- **THEN** the call prints the seat unit it stopped and exits 0, and the client prints `lane-gate: cancelled` and exits 130

#### Scenario: nothing runs {#deployment/FR-1517/S2}
- **WHEN** `lagrange-lane-gate REPO cancel` runs with every seat free
- **THEN** it prints `lane-gate: nothing to cancel` and exits 0

### Requirement: `deployment/FR-1495` - a nightly proof that cannot start records why

`lagrange-green` SHALL write `lagrange-green-failed` with the tip and the
reason, and a red `green-full` row when the verdict writer is installed, on
every exit before the proof other than a tip `lagrange-green-full` already
names. When the mirror is not writable it SHALL write that file under the
account's `$XDG_STATE_HOME/lagrange-green/REPO/` instead and exit non-zero.
When the `loop_host` role changes a loop account's groups, it SHALL restart
that account's user manager once no heavy run of the account is held, and
its converge check SHALL fail while the manager's groups lack the loop group.

#### Scenario: a mirror it cannot lock is a recorded red {#deployment/FR-1495/S1}
- **GIVEN** a mirror whose lock directory cannot be created by the account
- **WHEN** `lagrange-green MIRROR HELPER REPO` runs
- **THEN** it exits non-zero and `$XDG_STATE_HOME/lagrange-green/REPO/lagrange-green-failed` names the tip and the lock error

#### Scenario: a group change reaches the user manager {#deployment/FR-1495/S2}
- **GIVEN** a converged loop account whose user manager started before it joined the loop group
- **WHEN** the role converges
- **THEN** the manager is restarted with no heavy run held, and the converge check passes only once the manager's groups hold the loop group

### Requirement: `deployment/FR-1514` - a hand deploy sends exactly HEAD of a clean tree

`deploy.sh --push` SHALL refuse a checkout with changes `HEAD` does not hold, naming them and running nothing. From a clean one it SHALL send exactly `HEAD`, and the framework at the revision `mix.lock` pins. When the push target answers `sudo -n -l true` it SHALL converge the push tags before sending; when it does not it SHALL send without converging. A failed converge SHALL send nothing.

#### Scenario: a changed tree is refused {#deployment/FR-1514/S1}
- **GIVEN** a checkout with an untracked file and a modified tracked file
- **WHEN** `deploy.sh --push` runs
- **THEN** it exits non-zero naming both files, and converges and sends nothing

#### Scenario: a clean tree sends exactly HEAD {#deployment/FR-1514/S2}
- **GIVEN** a clean checkout with a framework dependency pinned in `mix.lock`
- **WHEN** `deploy.sh --push` runs against a target with sudo
- **THEN** the converge runs, then the checkout is sent, then the host half runs with `--host <HEAD>`
- **AND** the sent bundle's head is `HEAD` and the framework bundle's head is the pinned revision
- **AND** a framework checkout off the pin is refused before anything is sent

#### Scenario: a target with no sudo converges nothing {#deployment/FR-1514/S3}
- **GIVEN** a push target that refuses `sudo -n -l true`
- **WHEN** `deploy.sh --push` runs
- **THEN** no converge runs, the output names the target as having no root, and the deploy sends and runs the host half

#### Scenario: a failed converge sends nothing {#deployment/FR-1514/S4}
- **GIVEN** a converge that fails
- **WHEN** `deploy.sh --push` runs against a target with sudo
- **THEN** it exits non-zero naming the failed task and sends nothing

### Requirement: `deployment/FR-1515` - the cutover account's sudoers holds the unit operations and nothing wider

The cutover account's sudoers file SHALL grant, as root, exactly the `systemctl` unit operations `release.sh` runs, with no wildcard and no `ALL`; one root `systemd-run --scope` pinned to the build account's slice, user and group; and one entry running as the build account.

#### Scenario: the root unit operations are exact {#deployment/FR-1515/S1}
- **GIVEN** the sudoers file rendered for a product
- **WHEN** its root entries are read
- **THEN** the unit operations are exactly the list `release.sh` runs, none holding `*` or `ALL`

#### Scenario: the root scope is pinned to the build account {#deployment/FR-1515/S2}
- **GIVEN** the rendered file
- **WHEN** its `systemd-run` entries are read
- **THEN** there is one, pinned to `<product>-build.slice` and the build account's user and group

#### Scenario: one entry runs as the build account {#deployment/FR-1515/S3}
- **GIVEN** the rendered file
- **WHEN** its entries not running as root are read
- **THEN** there is exactly one, and it runs as the build account

### Requirement: `deployment/FR-1516` - a host action runs the installed deploy script

`host.deploy` and `host.rollback` SHALL run `deploy.sh` from `/usr/local/lib/lagrange/<product>/bin` on the host with `LAGRANGE_PRODUCT` set, and the workstation scripts SHALL be the package's own.

#### Scenario: deploy and rollback name the installed script {#deployment/FR-1516/S1}
- **GIVEN** a product with no `ops/host/deploy.sh`
- **WHEN** the host command for deploy and for rollback is built
- **THEN** each ends with the installed `deploy.sh` and its `--host` or `--rollback` flag, and sets `LAGRANGE_PRODUCT`
- **AND** the workstation `graders.sh` is the package's script with the product in its environment

### Requirement: `deployment/FR-527` - a heavy run waiting in the queue keeps no lane-gate seat from a light run

`lagrange-lane-gate REPO` SHALL keep at least one lane-gate seat of the
repository for light runs (`mix precommit` and `precommit-step:NAME`): a
heavy gate (`prepush`, `step:NAME`) SHALL take a lane-gate seat only while
fewer than `LANE_GATE_SEATS` minus one seats are held by heavy gates, or
when the repository has a single seat, and SHALL otherwise be refused at
once with exit 75, its line naming the heavy
runs that hold the seats. A light run SHALL be refused for busy seats only
when every seat is held.

#### Scenario: a precommit finds a seat while prepushes wait in the heavy queue {#deployment/FR-527/S1}
- **GIVEN** a repository with 8 lane-gate seats, 7 of them held by prepushes waiting in the heavy queue
- **WHEN** a precommit and then another prepush arrive
- **THEN** the precommit takes the eighth seat and runs, and the prepush is refused with exit 75 and a line naming the 7 heavy holders

#### Scenario: light runs may hold every seat {#deployment/FR-527/S2}
- **GIVEN** a repository with 2 lane-gate seats, one held by a precommit
- **WHEN** another precommit arrives
- **THEN** it takes the second seat

### Requirement: `deployment/FR-1942` - a deploy merges the serving commit it lacks

`mix host.deploy` SHALL read the serving commit from the host's `release` status item. Before any push, when HEAD does
not contain that commit, it SHALL fetch the commit from the deploy remote's `refs/deployed/<host>`, merge it into HEAD,
deploy the merge, and print the merged commits. On a conflict it SHALL abort the merge, leave the checkout as it was,
and refuse, naming the conflicting files and the serving commit. A serving commit it cannot fetch SHALL refuse, named as
unknown. `--replaces SHA` SHALL deploy HEAD unmerged when `SHA` is the serving commit, and SHALL refuse any other `SHA`.
A host serving nothing and `--dry-run` are not checked; `--allow-unmerged` does not skip the merge.

#### Scenario: a hotfix that is live is merged into the next deploy {#deployment/FR-1942/S1}
- **GIVEN** a host serving A, published at `refs/deployed/<host>`, and a checkout whose HEAD B lacks A and merges with it
  cleanly
- **WHEN** `mix host.deploy`, with or without `--allow-unmerged`, runs
- **THEN** HEAD is a merge of B and A, the host serves it, and the output names the commits in `B..A`

#### Scenario: a conflict or an unknown serving commit refuses {#deployment/FR-1942/S2}
- **GIVEN** a host serving A, and a HEAD B whose merge with A conflicts, or an A that the deploy remote does not hold
- **WHEN** `mix host.deploy` runs
- **THEN** it raises before any push, naming A and the conflicting files or A as unknown; HEAD is still B, the working
  tree unchanged, and the host still serves A

#### Scenario: a HEAD that contains the serving one, or a host serving nothing, deploys as it is {#deployment/FR-1942/S3}
- **GIVEN** a host serving A and a HEAD B that contains A, or a host serving nothing
- **WHEN** `mix host.deploy` runs
- **THEN** it deploys B without a merge

#### Scenario: naming the serving commit replaces it {#deployment/FR-1942/S4}
- **GIVEN** a host serving A and a HEAD B that lacks A
- **WHEN** `mix host.deploy --replaces A` runs, or `--replaces C` for a commit C that is not A
- **THEN** the first deploys B as it is; the second raises naming A

### Requirement: `deployment/FR-1943` - a deploy publishes what it made live

After a cutover succeeds, `mix host.deploy` SHALL push the deployed commit to `refs/deployed/<host>` on the deploy
remote, replacing the ref. A failed push SHALL fail the task's report naming the ref, while the release stays live.

#### Scenario: the live commit is fetchable by the next deployer {#deployment/FR-1943/S1}
- **GIVEN** a deploy of B from a branch the deploy remote does not hold
- **WHEN** the cutover succeeds
- **THEN** the deploy remote's `refs/deployed/<host>` names B, and a fresh clone can fetch B through it

#### Scenario: a refused push is reported {#deployment/FR-1943/S2}
- **GIVEN** a deploy remote that refuses the push
- **WHEN** the cutover succeeds
- **THEN** the report fails naming `refs/deployed/<host>`, and the host serves B

### Requirement: `deployment/FR-1944` - a live change trunk lacks is reported

`mix host.deploy` SHALL end with a `warn` line naming the live commits that the deploy remote's default branch lacks.
`mix host.status` SHALL report the same as a `warn` item, with merging them into that branch as its next step. When the
branch contains the serving one, neither reports it.

#### Scenario: a hotfix off trunk shows in status {#deployment/FR-1944/S1}
- **GIVEN** a host serving B, published at `refs/deployed/<host>`, and a deploy remote default branch that lacks B
- **WHEN** `mix host.deploy` ends or `mix host.status` runs
- **THEN** each prints a `warn` naming the commits in `main..B` and merging them; once main contains B, neither does

### Requirement: `deployment/FR-1937` - a person's gate runs as the seats' owner

`lagrange-lane-gate REPO ...`, run by an account that has no
`~/.config/lagrange/lane-gate-REPO.env` and sets no
`LAGRANGE_LANE_GATE_CONF`, SHALL look for `lane-gate-REPO.env` under each
home's `.config/lagrange/`. For the first one it can read whose home's
account it may act as without a password, it SHALL run itself as that
account with the same arguments and standard input. With no such file or
right it SHALL refuse as an account with no seats is refused.

#### Scenario: an account that may act as the owner {#deployment/FR-1937/S1}
- **GIVEN** an account with no lane-gate settings of `demo` and the right to act as `seats`, whose home holds `lane-gate-demo.env`
- **WHEN** it runs `lagrange-lane-gate demo prepush --detach`
- **THEN** the gate runs again as `seats` with the arguments `demo prepush --detach`

#### Scenario: an account that may not {#deployment/FR-1937/S2}
- **GIVEN** the same host and an account with no right to act as `seats`
- **WHEN** it runs `lagrange-lane-gate demo prepush`
- **THEN** it exits 2 with "demo has no lane-gate seats on this host" and runs nothing as `seats`

### Requirement: `deployment/FR-429` - the host status names an over-reserved gateway and starts that wait too long

`lagrange-status` SHALL print a `sandbox-capacity` item read from the
serving release: it SHALL fail naming the gateway and both amounts when
an available gateway's reserved memory exceeds its total, SHALL warn
naming the count and the oldest wait when a start has waited longer than
the capacity hold, and SHALL be ok naming the free memory otherwise.
`mix host.status` and `mix host.probe` SHALL report the item, with
`mix host.logs` of the release as the next step of a failure. When the
release cannot answer, the item SHALL warn naming that, and a product
without hosting SHALL get no item.

#### Scenario: an over-reserved gateway fails the status {#deployment/FR-429/S1}
- **GIVEN** an available gateway with 9216 MB reserved of 4600 MB
- **WHEN** `lagrange-status` runs
- **THEN** its `sandbox-capacity` item fails naming the gateway, `9216` and `4600`
- **AND** `mix host.status` reports it with `mix host.logs` as its next step

#### Scenario: starts waiting past the hold warn {#deployment/FR-429/S2}
- **GIVEN** a gateway with room below its total and three starts waiting, the oldest longer than the hold
- **WHEN** `lagrange-status` runs
- **THEN** the item warns naming `3` waiting and the oldest wait

#### Scenario: a release that cannot answer {#deployment/FR-429/S3}
- **GIVEN** a release whose sandbox launch tool has no `capacity` subcommand
- **WHEN** `lagrange-status` runs
- **THEN** the item warns that the release does not report capacity, and the status exit code is that of the other items

### Requirement: `deployment/FR-485` - a host's locale is UTF-8 system-wide
The toolchain converge SHALL set `LANG=C.UTF-8` in `/etc/default/locale`,
so a login session, a user manager and every unit it starts run under a
UTF-8 locale without a row's `env` naming one.

#### Scenario: a fresh host's locale file {#deployment/FR-485/S1}
- **GIVEN** a host whose `/etc/default/locale` names no `LANG`, or `LANG=C`
- **WHEN** the toolchain converge runs twice
- **THEN** the file holds `LANG=C.UTF-8`, and the second converge changes nothing

### Requirement: `deployment/FR-486` - a loop host converge ends by checking the gate environment
After its other tasks, the `loop_host` converge SHALL check, as the loop
owner through `lagrange-as`, that:

- `mix archive` under the pinned toolchain lists `hex`, and `phx_new` when
  `lagrange_toolchain_phx_new_accounts` names any account;
- the pinned BEAM, started under the locale `/etc/default/locale` sets,
  reports `utf8` as its native filename encoding;
- `git config init.defaultBranch` is `main`;
- each repository row with a `probe` runs it with the row's
  `env` and exits 0.

A failed check SHALL fail the converge, naming the account, the check,
what it found and the fix. Every failed check is named, not only the first.

#### Scenario: a host that holds every invariant {#deployment/FR-486/S1}
- **GIVEN** a converged loop host with `phx_new` in the pinned `MIX_HOME`, `LANG=C.UTF-8`, git's default branch `main`, and a row whose `probe` exits 0
- **WHEN** the check runs
- **THEN** it passes and changes nothing

#### Scenario: an archive the pinned toolchain does not find {#deployment/FR-486/S2}
- **GIVEN** `phx_new` only in the owner's `~/.mix`, so `mix archive` under the toolchain lists hex alone
- **WHEN** the check runs
- **THEN** the converge fails naming the owner, `phx_new` and the pinned Elixir's `MIX_HOME`

#### Scenario: a latin1 locale {#deployment/FR-486/S3}
- **GIVEN** `/etc/default/locale` holding `LANG=C`
- **WHEN** the check runs
- **THEN** the converge fails naming `latin1` and `LANG=C.UTF-8` in `/etc/default/locale` as the fix

#### Scenario: git starts repositories on master {#deployment/FR-486/S4}
- **GIVEN** git's `init.defaultBranch` set to `master` for the owner
- **WHEN** the check runs
- **THEN** the converge fails naming `init.defaultBranch` and `/etc/gitconfig`

#### Scenario: a row's probe fails {#deployment/FR-486/S5}
- **GIVEN** a prepush row `resher` with `env: %{"RESHER_TEST_PG" => "container"}` and a `probe` that exits 1 with "Cannot connect to the Docker daemon"
- **WHEN** the check runs
- **THEN** the converge fails naming `resher`, the probe and that line, and with the same probe exiting 0 it passes, the probe having seen `RESHER_TEST_PG=container`

### Requirement: `deployment/FR-1619` - a lane gate seat checks its checkout's lock before it takes the run

After it checks the run's commit out, the lane gate SHALL compare the checkout's `mix.lock` with the lock its `deps` were last fetched for, fetch once on a mismatch, and on a failed fetch SHALL end the run with exit 75 and the line `lane-gate: seat N of REPO is not ready: LINE` before any gate step runs.

#### Scenario: a failed fetch on a moved lock is environment {#deployment/FR-1619/S1}
- **GIVEN** a seat whose deps were fetched for lock A, a bundle whose `mix.lock` is B, and a stub `mix deps.get` that fails
- **WHEN** the lane gate runs `precommit`
- **THEN** it exits 75 with `is not ready:` and the stub gate command never ran

#### Scenario: an unchanged lock fetches nothing {#deployment/FR-1619/S2}
- **GIVEN** a seat whose deps were fetched for lock A and a bundle whose `mix.lock` is A
- **WHEN** the lane gate runs `precommit`
- **THEN** the stub `mix deps.get` was not called before the gate

### Requirement: `deployment/FR-1620` - the lane gate prints its run directory count

The lane gate's first line `lane-gate: seat N of REPO runs tree TREE ...` SHALL end with `; /tmp/gl-*: N, oldest H h`, N the number of `gl-*` directories at the top of the host's temp directory and H the age in hours of the oldest.

#### Scenario: the first line names the count {#deployment/FR-1620/S1}
- **GIVEN** a temp directory with three `gl-*` directories, the oldest 30 hours old
- **WHEN** the lane gate starts a run
- **THEN** its first line ends with `; /tmp/gl-*: 3, oldest 30 h`

### Requirement: `deployment/FR-1613` - a converge checks each map variable of the inventory against its role default

Before Ansible runs, `mix host.converge`, in every mode including `--check` and
`--dry-run`, SHALL read every `lagrange_` variable whose default in a role of
the pinned Lagrange is a map, and SHALL refuse when the inventory value of such
a variable for a targeted host has a key the default does not have or lacks a
key the default has. The refusal SHALL name the variable, the inventory file and
line that set it, the unknown keys, the missing keys and, for an unknown key,
the closest key of the default. Ansible SHALL NOT run.

#### Scenario: a renamed map key is refused before Ansible {#deployment/FR-1613/S1}
- **GIVEN** a host repository whose host vars set `lagrange_loop_lane_gate_max_seconds` with keys `precommit` and `heavy_s`, and a roles tree whose default has `precommit` and `heavy`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** it exits non-zero, the runner stub records no `ansible-playbook` call, and the output names the variable, the host vars file and line, `heavy_s` as unknown, `heavy` as missing and closest

#### Scenario: a matching map passes {#deployment/FR-1613/S2}
- **GIVEN** the repository of S1 with keys `precommit` and `heavy`
- **WHEN** `mix host.converge --dry-run` runs
- **THEN** the map check passes and the converge goes on to Ansible

### Requirement: `deployment/FR-1614` - a renamed role variable or map key is read under its old name for one release

A rename of a `lagrange_` role variable or of a key of a map default SHALL add a
row `old`, `new`, `until` to
`packages/lagrange_host/priv/ansible/roles/base/vars/old_names.yml`, `until` at
most one release ahead. Until that date the `base` role SHALL set the new name
from an inventory that sets the old one and name the old one once in the play's
output. The `role_render` step SHALL fail a diff that removes a `lagrange_` name
or a map key from a role's defaults with no row for it.

#### Scenario: an old key still converges {#deployment/FR-1614/S1}
- **GIVEN** a table row `lagrange_loop_lane_gate_max_seconds.heavy_s -> lagrange_loop_lane_gate_max_seconds.heavy` with a future `until`, and an inventory that sets `heavy_s`
- **WHEN** the `loop_host` role renders `lane-gate.env.j2`
- **THEN** `LANE_GATE_MAX_S_HEAVY` holds the inventory's `heavy_s` value and the output names the old key once

#### Scenario: a rename without a row is refused {#deployment/FR-1614/S2}
- **GIVEN** a diff that renames the `heavy` key of a role default and adds no table row
- **WHEN** `role_render` runs
- **THEN** it fails naming the removed key and the table file

### Requirement: `deployment/FR-416` - a prepush run of a branch proves its commit merged with the mirror's main, or refuses on a conflict

For a run of a branch other than `main`, `lagrange-prepush` SHALL check out the run's commit S. When S does not contain the mirror's main M, it SHALL merge M into S in the seat clone. The merge SHALL use the identity `lagrange-prepush`, the committer date of M and the message `Merge main <M short> into <branch> at <S short> for prepush`, and the log SHALL print `refresh: <S short> + main <M short> = <R short>`. The unit SHALL then run the derive phase of `coding-loop/FR-389` on the merge R and SHALL run the gate on R. The unit SHALL do this when it starts, and SHALL do it again as the `GATEHOUSE_BASE_REFRESH` command of `testing/FR-1316`. That command SHALL first drop what an earlier derive left. A merge that conflicts SHALL be aborted and SHALL end the run before its first step, with exit 1 and a verdict row `stale base` that names M and each conflicting path. A run whose S contains M SHALL prove S unchanged. A run of `main`, and a nightly run, SHALL never be merged and SHALL set no refresh command.

#### Scenario: the train that waited behind two runs {#deployment/FR-416/S1}
- **GIVEN** a fixture mirror where branch `land/x` is at S, cut from main A, and main has moved to B by a commit that touches no file S changes
- **WHEN** a run of `land/x` at S starts, and again when its gate finds the base behind after its wait
- **THEN** the log holds `refresh: <S short> + main <B short> = <R short>`, R has parents S and B, the gate's base line names B, and no `testing/FR-1234` refusal is printed

#### Scenario: a conflicting main {#deployment/FR-416/S2}
- **GIVEN** the mirror of S1, where B changes a line of `mix.lock` that S also changes
- **WHEN** the run starts
- **THEN** it ends with exit 1 before any step, the verdict row reads `stale base` and names B and `mix.lock`, the seat clone holds no merge in progress, and the seat is free within 5 s

#### Scenario: a branch already on main {#deployment/FR-416/S3}
- **GIVEN** a branch at S that contains the mirror's main
- **WHEN** its run starts
- **THEN** no merge is made and the gate proves S

#### Scenario: main itself {#deployment/FR-416/S4}
- **GIVEN** a run of `main` at S while the mirror's `main` has moved past S
- **WHEN** it starts
- **THEN** no merge is made and no `GATEHOUSE_BASE_REFRESH` is set in its unit

### Requirement: `deployment/FR-417` - a green refreshed run names and publishes the merge it proved

When a run that refreshed ends green, its verdict row SHALL name the merge R as its commit and S as `refreshed_from`. `lagrange-prepush --wait` SHALL print `refreshed <S short> to <R short>`. The unit SHALL push R to the branch on the mirror it fetched from, as a fast-forward leased on S. When the lease fails because the branch has moved past S, the unit SHALL keep the verdict and print `refresh: <branch> moved past <S short>, <R short> not published`. A run that ends red SHALL push nothing. A run that did not refresh SHALL record its verdict as today.

#### Scenario: a green refresh lands as proved {#deployment/FR-417/S1}
- **GIVEN** the run of `deployment/FR-416/S1`, ending green
- **WHEN** the unit ends
- **THEN** the verdict row names R and `refreshed_from` S, the mirror's `land/x` is R, and `--wait` printed `refreshed <S short> to <R short>`

#### Scenario: the branch moved meanwhile {#deployment/FR-417/S2}
- **GIVEN** the run of S1, where a person pushed T on top of S to `land/x` while it ran
- **WHEN** the unit ends green
- **THEN** `land/x` stays T, the verdict row names R, and the log names `land/x`, S and R as not published

#### Scenario: a red refresh {#deployment/FR-417/S3}
- **GIVEN** the run of S1, ending red
- **WHEN** the unit ends
- **THEN** `land/x` stays S and the verdict row names R and `refreshed_from` S

### Requirement: `deployment/FR-12260` - a loop host converges itself from the landed main of the mirror it names

When `lagrange_loop_self_converge` names a mirror row, the post-receive hook of that mirror SHALL write the sha a push moved `main` to into the request directory, which only the loop owner may write, and SHALL write nothing for a pusher who may not. A root oneshot unit SHALL take the newest request and SHALL refuse a sha the mirror's `main` does not hold, one that does not descend from the commit the host was last converged to, and a request that is no hex sha. It SHALL run the play an operator's converge left on the host, with the roles of the landed commit and the tags `base` and `loop_host`. When neither `packages/*/priv/ansible` nor `services.env` differs between the two commits, it SHALL run only the tasks of that play that bring the steward's own checkout to the landed commit and compile it, because the steward runs from that code, and SHALL move the `commit` line of the host's source record. Each accepted or refused sha SHALL end in one `converge` verdict row. A refusal or a failed play SHALL be red and SHALL fail the unit, and the converged commit SHALL stay as it was. A request written during a run SHALL cost one more run, at the newest sha.

#### Scenario: a landed role runs the kept play with the roles of that commit {#deployment/FR-12260/S1}
- **GIVEN** a host converged to the first commit of its mirror's main, and a landed commit that changes a role file
- **WHEN** the unit takes the request
- **THEN** the play runs once in the kept directory with that commit's roles, the row is green, the converged commit is the landed one, and nothing else of the commit is on the host

#### Scenario: a landing that changes no role moves the source record alone {#deployment/FR-12260/S2}
- **GIVEN** the same host and a landed commit that changes only `lib/`
- **WHEN** the unit takes the request
- **THEN** the only play is that of the steward's checkout, the `commit` line of the source record names the landed commit, and the row is green

#### Scenario: a commit main lacks and one behind the converged commit are refused {#deployment/FR-12260/S3}
- **GIVEN** requests that name a commit only a lane branch holds, the commit before the converged one, and shell text
- **WHEN** the unit takes each
- **THEN** each run exits 1, no play runs, the two shas have a red row, and the text is not run

#### Scenario: a failed play is red and the next landing starts from the same commit {#deployment/FR-12260/S4}
- **GIVEN** a landed role change whose play fails, and a later landing that changes only `lib/`
- **WHEN** the unit takes both, one after the other
- **THEN** the first run exits 1 with a red row that names the failure, and the second runs the play

#### Scenario: a landing during the play costs one more run at the newest commit {#deployment/FR-12260/S5}
- **GIVEN** a play during which a newer sha is requested
- **WHEN** the play ends
- **THEN** the same unit run converges to the newer sha

#### Scenario: a pusher who may not write the request asks for nothing {#deployment/FR-12260/S6}
- **GIVEN** a push to that mirror's main by an account that may not write the request directory
- **WHEN** the hook runs
- **THEN** the push is accepted and no request exists

### Requirement: `deployment/FR-12261` - an operator's converge leaves on the host what its self converge runs from

With `lagrange_loop_self_converge` set, the `loop_host` role SHALL leave, owned by root, the play's directory with its inventory and collections, the values the caller passed beside the inventory, the helper and its two units, with the path unit enabled. A self converge SHALL copy no play over the one it runs from. With the name empty, which is the default, the role SHALL stop and disable the path unit, and the hook SHALL write no request.

#### Scenario: the converge leaves the play, its values and the units {#deployment/FR-12261/S1}
- **GIVEN** a host repository that names the mirror
- **WHEN** the role's tasks run
- **THEN** the play, its values and both units are on the host, the path unit is enabled, a push to the named mirror's main writes the request, and a push to another mirror writes none

#### Scenario: an empty name stops the act {#deployment/FR-12261/S2}
- **GIVEN** the default
- **WHEN** the role's tasks run
- **THEN** the path unit is disabled and a push writes no request

### Requirement: `deployment/FR-598` - the restore check compares with what the dump held

The restore check of `deployment/FR-374` SHALL read the running cluster's
inventory (each database with its user table count) before and after the dump
and SHALL expect in the restored server every database that the dump connects
to and whose line is the same in both readings, each with that table count. A
database created, dropped or changed while the dump runs, or dropped after it,
SHALL NOT decide the verdict. An expected database missing from the restore or
holding fewer tables SHALL fail the run naming it and keep the dump.

#### Scenario: a database dropped during the dump does not fail the check {#deployment/FR-598/S1}
- **GIVEN** a running cluster from which one database is dropped while the dump runs, so the dump and its restore still hold it
- **WHEN** the daily run checks the restore
- **THEN** the check passes and counts the databases the dump held

#### Scenario: a table lost in the restore still fails {#deployment/FR-598/S2}
- **GIVEN** a restore in which a dumped database holds one table fewer than the cluster did during the dump
- **WHEN** the daily run checks the restore
- **THEN** the run exits non-zero naming that database and the dump is kept

### Requirement: `deployment/FR-9182` - a files gate with no test summary or no test run fails

A files gate (`deployment/FR-1623`) whose runs all exit 0 SHALL exit 1, and
its summary line SHALL say `exit 1`, when a directory's run printed no test
summary or when the runs' tests less their excluded ones are 0.

#### Scenario: a run cut off with no summary fails {#deployment/FR-9182/S1}
- **GIVEN** a stub `mix test` that prints a `FATAL 3D000` line and no summary, and exits 0
- **WHEN** the files gate runs its file
- **THEN** it prints `files: . printed no test summary` and `files: 0 tests, 0 failures in 1 directories, exit 1`, and exits 1

#### Scenario: no test run fails {#deployment/FR-9182/S2}
- **GIVEN** a stub `mix test` that prints `0 tests, 0 failures`, and one that prints `2 tests, 0 failures, 2 excluded`, each exiting 0
- **WHEN** the files gate runs each alone
- **THEN** each exits 1, and a run of it beside a file whose tests ran exits 0

### Requirement: `deployment/FR-1678` - a main prove waits for a seat, goes first and ends superseded

An attached `lagrange-lane-gate REPO prepush` whose commit is the tip of the mirror's default branch SHALL NOT be refused for held seats. It SHALL wait until a seat is free, print "the prove of main SHA waits for the next free seat", and take the next free seat. While it waits, every other claim of REPO SHALL be refused with 75 and "the prove of main SHA waits for the next free seat and goes first". Once the default branch no longer points at SHA, the waiting or running prove SHALL end with 75 and "lane-gate: main moved on from SHA; this prove is superseded".

#### Scenario: a main prove waits and goes first {#deployment/FR-1678/S1}
- **GIVEN** three seats, all held, and a prepush of the mirror's default branch tip
- **WHEN** a step:affected claim comes while the prove waits and a seat is then freed
- **THEN** the step:affected claim is refused naming the prove, and the prove takes the freed seat and runs

#### Scenario: a superseded prove ends {#deployment/FR-1678/S2}
- **GIVEN** a waiting main prove
- **WHEN** the default branch moves past its commit
- **THEN** it exits 75 with "this prove is superseded" and runs nothing

### Requirement: `deployment/FR-1679` - no alone rerun starts once the rerun time is up

A run with a deadline at its start SHALL get `GATEHOUSE_RERUNS_UNTIL`, its deadline less a sixth of its wall time, in seconds since the epoch. A test lane SHALL start no alone rerun at or after that time. It SHALL print "not rerun alone, the rerun time GATEHOUSE_RERUNS_UNTIL is up" for each test it did not rerun, and that lane SHALL stay failed.

#### Scenario: a failed test past the rerun time {#deployment/FR-1679/S1}
- **GIVEN** a lane whose test fails on its first run, and a rerun time already past
- **WHEN** the lanes run
- **THEN** the test runs once, the lane fails and the "not rerun alone" line names it

### Requirement: `deployment/FR-1680` - a kept green verdict answers the same tree, gate and main

A run that exits 0 SHALL keep its log, keyed by its tree, its gate and the tip of the mirror's default branch at its start, for one day. A later claim with the same tree, gate and tip SHALL print "lane-gate: tree TREE passed gate GATE on main SHA; answered from that verdict" and the kept log, and exit 0 without a run. A run that exits non-zero SHALL keep nothing.

#### Scenario: the same tree on the same main {#deployment/FR-1680/S1}
- **GIVEN** a green precommit of a tree
- **WHEN** the same tree's precommit is claimed again, and then again after main moves
- **THEN** the first repeat is answered from the verdict with no run, and the one after main moved runs

#### Scenario: a red keeps nothing {#deployment/FR-1680/S2}
- **GIVEN** a red precommit of a tree
- **WHEN** the same tree's precommit is claimed again
- **THEN** it runs

### Requirement: `deployment/FR-1681` - a claim takes the free seat on its base first

A claim SHALL take, among the free seats, first one whose clone's HEAD is the bundle's base, and otherwise the first free seat.

#### Scenario: the warm seat {#deployment/FR-1681/S1}
- **GIVEN** two free seats, the first one's clone on another commit and the second on the bundle's base
- **WHEN** a precommit is claimed
- **THEN** it runs on seat 2

### Requirement: `deployment/FR-2023` - the lane gate runs a prepush only for a grant holder

`lagrange-lane-gate REPO GATE` SHALL exit 77, starting nothing and claiming
no seat, for the gate `prepush`, `step:gatehouse.lanes`, or a `mix:SPEC`
whose environment holds `GATEHOUSE_ACTOR=agent` and whose task is `prepush`
(or `gatehouse.run prepush`), `gatehouse.lanes` or `test.lanes` with no
argument but `--full`, unless the request carries `--grant=HOLDER` or, for a mix
gate, the spec's environment record `GATEHOUSE_PREPUSH_BY=HOLDER`, where
HOLDER is `loop-train`, `loop-verdict`, `orchestrator` or `person`. The
refusal SHALL name the instead and that the train runs the one prepush.
`Gatehouse.HeavyRun.Remote` SHALL pass `--grant` with the caller's holder
whenever it has one, and `lagrange-trainq` SHALL pass `--grant=orchestrator`
on its prepush runs.

#### Scenario: an ungranted prepush is refused {#deployment/FR-2023/S1}
- **GIVEN** a lane-gate seat of REPO
- **WHEN** a caller runs `lagrange-lane-gate REPO prepush < BUNDLE` with no `--grant`
- **THEN** it exits 77 with the refusal and no seat is claimed

#### Scenario: a granted prepush is admitted {#deployment/FR-2023/S2}
- **GIVEN** a lane-gate seat of REPO
- **WHEN** a caller runs `lagrange-lane-gate REPO prepush --grant=loop-train --class main < BUNDLE`
- **THEN** it is not refused for the grant

#### Scenario: a mix spec for the full suite is refused without the grant {#deployment/FR-2023/S3}
- **GIVEN** a `mix:SPEC` whose arguments are `gatehouse.lanes` and whose environment holds `GATEHOUSE_ACTOR=agent`
- **WHEN** a caller runs it with no grant, then with `e:GATEHOUSE_PREPUSH_BY=loop-verdict` in the spec
- **THEN** the first exits 77 and the second is not refused for the grant

#### Scenario: the remote client passes the grant {#deployment/FR-2023/S4}
- **GIVEN** `GATEHOUSE_PREPUSH_BY=loop-train` in the caller's environment
- **WHEN** `Gatehouse.HeavyRun.Remote` starts `prepush` on a seat
- **THEN** its `lagrange-lane-gate` arguments carry `--grant=loop-train`

### Requirement: `deployment/FR-9345` - a coder's build root holding another account's files is copied again

A turn run as another account (`deployment/FR-494`) SHALL copy its `_build/as-USER/ENV` again from the worktree's `_build/ENV` when any path in it is owned by another account, even when its seed matches `mix.lock`; when such a path is still there after the copy, the turn SHALL name it on stderr with "not owner" instead of leaving every mix call to fail on it.

#### Scenario: a root of the coder's name holding another account's files is made again {#deployment/FR-9345/S1}
- **GIVEN** a worktree whose `_build/as-USER/test` was seeded with the current `mix.lock` and holds a file another account owns
- **WHEN** a turn as USER starts
- **THEN** that root holds the worktree's `_build/test` content again

### Requirement: `deployment/FR-395` - a prepush starts on a host that has room and logs its load

The prepush unit, before it runs `mix prepush`, SHALL wait while the 5-minute load average is over `PREPUSH_START_LOAD` (the role's default is the host's core count), reading it every `LAGRANGE_PREPUSH_POLL` seconds and writing one `waiting: load L over T` line to the run's log a minute. It SHALL start when the load is at or under the threshold, or after `PREPUSH_START_WAIT` minutes (default 20) with a `started over load L` line. A load it cannot read SHALL start the run at once with `load unknown`. The log SHALL hold `load start L` before the first step and `load end L` after the last, read as the threshold is read.

#### Scenario: a loaded host delays the start {#deployment/FR-395/S1}
- **GIVEN** `PREPUSH_START_LOAD=16` and a load reader that returns 40, 40, then 12
- **WHEN** a prepush starts
- **THEN** its log holds a `waiting: load 40` line before `load start 12`, and no step ran before the third reading

#### Scenario: a quiet host starts at once and logs both loads {#deployment/FR-395/S2}
- **GIVEN** `PREPUSH_START_LOAD=16` and a load reader that returns 5 then 9
- **WHEN** a prepush runs to its end
- **THEN** its log holds `load start 5` before the first step and `load end 9` after the last

#### Scenario: the wait is bounded {#deployment/FR-395/S3}
- **GIVEN** `PREPUSH_START_WAIT=1` and a load reader that always returns 40
- **WHEN** a prepush starts
- **THEN** it starts after one minute with `started over load 40` in its log

#### Scenario: an unreadable load does not hold the run {#deployment/FR-395/S4}
- **GIVEN** a load reader that fails
- **WHEN** a prepush starts
- **THEN** it starts at once and its log holds `load start unknown`

### Requirement: `deployment/FR-411` - a backup step clears a lock whose holder is gone before it takes the repository

With backups on, the role SHALL install `<product>-restic-unlock` (root, mode 0755) and the files snapshot and the files prune SHALL run it before each restic step that takes a repository lock: `backup`, `forget`, `prune` and `check`. The helper SHALL run `restic unlock` and SHALL NOT pass `--remove-all`, so only a lock whose holder PID is gone on this host, or which was not refreshed past restic's stale age, is removed. For each lock it removed it SHALL log one `signal=` line at warning priority naming the lock id, holder PID, host and creation time, and SHALL log nothing when it removed none. A lock whose holder is alive SHALL be kept and the step SHALL wait on `--retry-lock` as before. When `restic unlock` or the lock listing fails, the helper SHALL write `restic unlock failed: <reason>` to the unit's detail file and exit non-zero, so the unit fails with that cause. A second converge SHALL change nothing.

#### Scenario: a stale lock from a dead PID is cleared and the prune runs {#deployment/FR-411/S1}
- **GIVEN** the repository holds a lock whose holder PID no longer runs, created 38 hours ago
- **WHEN** the files prune runs
- **THEN** the lock is removed, one `signal=` line names its id, PID, host and time, and `forget`, `prune` and `check` run and exit 0

#### Scenario: a live lock is kept and the prune waits {#deployment/FR-411/S2}
- **GIVEN** a drill restore holds a lock and its PID is running
- **WHEN** the files prune runs
- **THEN** the lock is not removed, no `signal=` line is logged, and `forget` waits on `--retry-lock` and runs once the lock is released

#### Scenario: an unlock that fails fails the unit with a named cause {#deployment/FR-411/S3}
- **GIVEN** `restic unlock` exits non-zero
- **WHEN** the files prune or the files snapshot runs
- **THEN** no locking restic step runs, the script exits non-zero, and the unit's detail file reads `restic unlock failed:` followed by the reason

#### Scenario: no step widens the removal {#deployment/FR-411/S4}
- **GIVEN** the rendered snapshot, prune and unlock scripts
- **WHEN** every restic call in them is read
- **THEN** none passes `--remove-all`, the unlock, listing and cat calls pass `--no-lock` where they read, and the snapshot runs the helper once before `backup` while the prune runs it before each of `forget`, `prune` and `check`

### Requirement: `deployment/FR-9354` - a loop host whose loop root cannot clone gets the loop volume

`lagrange_loop_volume` SHALL default to `auto`: the converge probes the loop root (or its nearest existing parent) with
`cp --reflink=always` of a scratch file, and when the probe fails it SHALL make and fill the sparse XFS loop volume
(`mkfs.xfs -m reflink=1`, the existing `loop_volume.yml` rules: sized from the free space, moved piece by piece while
idle, fstab bind mounts). `true` keeps it on and `false` off. A loop root already on a reflink file system SHALL be
left as it is. The probe SHALL run in check mode and leave no file.

#### Scenario: the probe tells full copies from clones {#deployment/FR-9354/S1}
- **GIVEN** a loop root, or a missing one under an existing parent, where `cp --reflink=always` fails
- **WHEN** `lagrange-loop-volume probe` runs
- **THEN** it prints `full FSTYPE`; where the clone succeeds it prints `reflink`; no probe file is left

#### Scenario: auto turns the volume on by the probe {#deployment/FR-9354/S2}
- **GIVEN** the role's defaults
- **WHEN** the loop host converges
- **THEN** `lagrange_loop_volume` is `auto`, the volume tasks run unless it is `false`, and the package, image and move tasks run only after the probe and only when it is on or the probe found full copies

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

### Requirement: `deployment/FR-2233` - a named host account reads product databases and nothing else

The `databases` role SHALL, for each row `{account, databases}` of `lagrange_db_readers` whose account exists on the host, make the account's peer login with no attribute and no password, set its `default_transaction_read_only` to on, and grant it in each named database that exists CONNECT, USAGE on `public`, SELECT on the tables and sequences of `public`, and SELECT on those the database owner creates later. It SHALL grant nothing that writes. A row with `state: absent` SHALL drop the account's grants in each named database and then its login. An account the host lacks or a database that does not exist SHALL be skipped with a message, and the converge SHALL go on.

#### Scenario: a reader reads, now and later, and writes nothing {#deployment/FR-2233/S1}
- **GIVEN** a row naming an existing account and two existing databases
- **WHEN** the role converges
- **THEN** the account's login holds no attribute and no password, its transactions are read-only by default, and in each database it holds CONNECT, USAGE on `public`, SELECT on tables and sequences, and default SELECT for the database owner, and no write privilege

#### Scenario: a removed reader loses its grants and login {#deployment/FR-2233/S2}
- **GIVEN** a row with `state: absent` for an account that holds a reader login
- **WHEN** the role converges
- **THEN** the account's grants are dropped in each named database and its login is dropped

#### Scenario: what the host lacks is skipped {#deployment/FR-2233/S3}
- **GIVEN** a row naming an account the host lacks, and a row naming a database that does not exist
- **WHEN** the role converges
- **THEN** each is reported and skipped, and the converge does not fail

### Requirement: `deployment/FR-496` - the lane gate prepares a row's assets

When the repository row of a lane gate names `assets`, `lagrange-lane-gate REPO` SHALL run the browser preparer of `deployment/FR-358` in the seat clone's `assets` directory after `mix deps.get` and before the gate, and SHALL keep `<assets>/node_modules` across runs, so a run on an unchanged lock file installs nothing. A row without `assets` SHALL prepare nothing.

#### Scenario: the first run prepares the assets before the gate {#deployment/FR-496/S1}
- **GIVEN** a lane-gate row with `assets: assets` and a seat clone without `assets/node_modules`
- **WHEN** a lane runs `lagrange-lane-gate REPO precommit`
- **THEN** the preparer runs in the seat clone's `assets` after `mix deps.get`, and the gate sees the installed `node_modules`

#### Scenario: a second run on the same lock file keeps node_modules {#deployment/FR-496/S2}
- **GIVEN** a seat whose `assets/node_modules` the previous run installed
- **WHEN** the next run on the same lock file starts
- **THEN** the clean keeps `assets/node_modules` and the preparer installs nothing

#### Scenario: a row without assets prepares nothing {#deployment/FR-496/S3}
- **GIVEN** a lane-gate row without `assets`
- **WHEN** a lane runs the gate
- **THEN** only `mix deps.get` runs before it

### Requirement: `deployment/FR-498` - a host with browser tests carries the browser's libraries

When any repository row of a loop or check host names `assets`, the `loop_host` role SHALL install, as root, the system libraries Playwright's chromium loads (`lagrange_loop_browser_packages`) before it reads the browser's sandbox back. On such a host the read-back SHALL fail a browser that does not load a shared library.

#### Scenario: a row with assets installs the libraries first {#deployment/FR-498/S1}
- **GIVEN** a host whose row names `assets: assets`
- **WHEN** the operator converges it
- **THEN** the libraries of `lagrange_loop_browser_packages` are installed before the browser's sandbox read-back

#### Scenario: a missing library fails the read-back {#deployment/FR-498/S2}
- **GIVEN** a host with the browser's libraries installed, and a browser that does not load one
- **WHEN** the converge reads the browser's sandbox back
- **THEN** the converge fails and names the browser's error

### Requirement: `deployment/FR-499` - the probe starts the browser once

When a repository row of the host names `assets`, `mix host.probe --loop` SHALL start the account's installed headless shell once, headless on a blank page, and print a `browser` row: `ok` when it starts, `fail` naming each shared library it lacks with the converge as the next step, and `warn` when no browser is installed yet. A host whose rows name no `assets` SHALL print no `browser` row.

#### Scenario: an installed browser starts once {#deployment/FR-499/S1}
- **GIVEN** a host whose row names `assets`, with the headless shell installed for the loop owner
- **WHEN** the operator runs `mix host.probe --loop`
- **THEN** the `browser` row is `ok` and the shell ran once with `--headless --dump-dom about:blank`

#### Scenario: a missing library fails naming it {#deployment/FR-499/S2}
- **GIVEN** a headless shell that exits 127 with `error while loading shared libraries: libnspr4.so`
- **WHEN** the operator runs `mix host.probe --loop`
- **THEN** the `browser` row is `fail`, names `libnspr4.so`, and its next step is `mix host.converge --host NAME`

### Requirement: `deployment/FR-386` - a start with every seat busy queues and returns its id

When every seat of `PREPUSH_SEATS` is held, `lagrange-prepush` SHALL enqueue the run through `mix gatehouse.heavy enqueue` with the branch and the sha, print `queued <id>` and exit 0, and SHALL NOT refuse. `lagrange-prepush --wait ID` SHALL accept a queued or running id and return what `mix gatehouse.heavy wait ID` returns. A start of a branch other than `main` SHALL end each queued run of the same branch whose sha is an ancestor of the new sha with state `superseded`, and a `wait` on it SHALL return exit 130 with `superseded by <short>` in its log. A queued run of `main` SHALL never be superseded. The binding of seats by `deployment/FR-317` stays: a queued run holds no seat.

#### Scenario: a busy seat enqueues {#deployment/FR-386/S1}
- **GIVEN** `PREPUSH_SEATS=2` and two active prepush units
- **WHEN** a third start arrives
- **THEN** it exits 0 printing `queued <id>`, no `all 2 seats` refusal is printed, and no third unit runs until a seat frees

#### Scenario: wait on a queued id {#deployment/FR-386/S2}
- **GIVEN** a queued run whose predecessor then ends green and the run then ends red with exit 3
- **WHEN** `lagrange-prepush --wait <id>` runs before the run was admitted
- **THEN** it returns when the run ends, exits 3 and prints the log tail

#### Scenario: a newer sha supersedes a queued older one {#deployment/FR-386/S3}
- **GIVEN** a queued run of a commit on branch `lane` and the seats still busy
- **WHEN** a start arrives for a descendant commit of `lane`
- **THEN** the older run is `superseded`, `wait` on it exits 130 with `superseded by <short>`, and the new run is queued

#### Scenario: main and siblings are left alone {#deployment/FR-386/S4}
- **GIVEN** a queued run of a commit on `main` and a queued run of a commit on `lane`
- **WHEN** a start arrives for a descendant of the `main` commit and another for a sibling commit of `lane`
- **THEN** neither queued run is superseded

### Requirement: `deployment/FR-2201` - a fleet row may be both a loop host and a check host, and routes to its own seats first

A fleet row's `role` MAY be the list `[:loop, :check]`; a single `:loop` or `:check` SHALL keep its meaning, and a list that is empty or names another role SHALL be refused on read, naming the row. Such a row SHALL count as a loop row (it may be the git primary, `deployment/FR-2042`) and as a check row (its mirror takes every head, `deployment/FR-1529`, and it gets the workstations' keys, `deployment/FR-484`). `LagrangeHost.Fleet.derive/2` SHALL give it `check_hosts` and seats naming itself first, then each other check host holding one of its products in row order, so its `lagrange-mix` sends a run to another host only on the overflow of `coding-loop/FR-1919`; its `peers` and `known_hosts` SHALL include itself. Its `authorized` SHALL hold one line per client key: `restrict` for itself and for each host that routes heavy runs to it, the `git-shell` command for a host that only forwards to it. A loop row MAY name `checks`, a list of row names; its `check_hosts` and seats SHALL then hold only the check hosts it names, in the same order, and a `checks` that is not a list of names SHALL be refused on read, naming the row. A row of one role SHALL derive as before. `mix host.fleet primary NAME` for a row that already holds `:loop` SHALL keep every row's role.

#### Scenario: a row of both roles routes to its own seats first {#deployment/FR-2201/S1}
- **GIVEN** rows `other` (check: lagrange), `self` (loop and check: lagrange, resher) and `far` (loop: lagrange), `primary: "self"`
- **WHEN** each host's values are derived
- **THEN** `self`'s `check_hosts` are `self` with lagrange and resher, then `other` with lagrange, its seats name `self` then `other` for lagrange and `self` for resher, its known hosts hold its own host key, it forwards lagrange to `other` without a hold, `far` routes to `other` then `self` in row order, and `other` admits `self`'s key with `restrict`

#### Scenario: a row of both roles admits its routers with restrict and a forwarder with git-shell {#deployment/FR-2201/S2}
- **GIVEN** the rows of S1 and `primary: "far"`, so `other` forwards lagrange to `self`
- **WHEN** `self`'s values are derived
- **THEN** its `authorized` is `other`'s key with the `git-shell` command, then its own key and `far`'s key with `restrict`, and it is a target of `far`'s lagrange from `other` and `far`

#### Scenario: a role list outside the two roles is refused {#deployment/FR-2201/S3}
- **GIVEN** a row `self` whose role is `[]`, then `[:loop, :serve]`
- **WHEN** the fleet is read
- **THEN** each is refused naming `self` and its role

#### Scenario: the primary moves to a row of both roles {#deployment/FR-2201/S4}
- **GIVEN** a fleet whose `check` row holds both roles and whose primary is the loop row `dev`
- **WHEN** `mix host.fleet primary check` runs with scripted transfers and converges
- **THEN** `check` is the primary and every row keeps its role

#### Scenario: a loop row's checks keep its routes to the hosts it names {#deployment/FR-2201/S5}
- **GIVEN** the rows of S1 with `checks: ["self"]` on `self` and on `far`
- **WHEN** each host's values are derived
- **THEN** `self` and `far` route only to `self`, `self`'s seats name only itself, `other` admits only `self`'s key, the forwarder of its mirror, and a `checks` that is not a list is refused naming the row

### Requirement: `deployment/FR-2213` - an instance of a product is a tenant row that names its release

A `lagrange_tenants` row MAY set `release: R`, making it an instance of the product whose `ops/host.exs` release is R. `mix host.converge`, `mix host.deploy`, `mix host.rollback` and `mix host.status` SHALL take `--instance NAME` and SHALL then act on that row only, with every account, path, unit, env file, database, database role, site file and live-commit ref named for NAME and the release R built and run, leaving every other row's files, units and releases untouched. An `--instance` that names no row of the product's inventory, a row with no `release:`, or a row whose `release:` is not the product's release SHALL be refused before anything runs on a host, naming the product's instance rows. Without `--instance` each command SHALL behave exactly as it does without the `release:` key.

#### Scenario: a staging instance is named for its row {#deployment/FR-2213/S1}
- **GIVEN** a product with release `axonn` whose inventory lists `axonn` (index 0) and `axonnstage` (index 2, `release: axonn`, domains `stage.axonn.io`)
- **WHEN** `mix host.converge --instance axonnstage --dry-run` and `mix host.deploy --instance axonnstage --dry-run` run
- **THEN** the converge passes `lagrange_product=axonnstage` and `lagrange_release_name=axonn` and serves on port 4400, the deploy's command names `/opt/axonnstage`, `/etc/axonnstage` and the `axonnstage` accounts and no path or account of `axonn`, and its live-commit ref is `refs/deployed/HOST.axonnstage`

#### Scenario: production without the switch is unchanged {#deployment/FR-2213/S2}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.converge --dry-run` and `mix host.deploy --dry-run` run without `--instance`
- **THEN** their commands and extra vars are byte for byte those of the same inventory without the `axonnstage` row

#### Scenario: a switch naming no instance is refused {#deployment/FR-2213/S3}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.deploy --instance axonnqa`, or `mix host.deploy --instance axonn`, runs
- **THEN** it raises naming `axonnstage` as the product's instance, and nothing is sent to the host

### Requirement: `deployment/FR-2214` - an instance writes its runtime routes under its own name

The host SHALL write `LAGRANGE_INSTANCE=NAME` into an instance's release env, and the release's Caddy route reconciler SHALL prefix every runtime route it writes with that name, or with the product's slug when the variable is absent, so the reconcilers of two instances on one Caddy never replace each other's routes. The edge SHALL accept a row whose `release:` names the product for a part that writes runtime routes.

#### Scenario: staging routes carry the instance's prefix {#deployment/FR-2214/S1}
- **GIVEN** a release started with `LAGRANGE_INSTANCE=axonnstage`
- **WHEN** its reconciler writes a route
- **THEN** the route's id starts with `axonnstage-`, and a release with no `LAGRANGE_INSTANCE` still writes `axonn-`

#### Scenario: the edge accepts an instance of the route-writing product {#deployment/FR-2214/S2}
- **GIVEN** the inventory of `deployment/FR-2213/S1` with `axonnstage` naming the part that writes runtime routes
- **WHEN** the edge parts are checked
- **THEN** the check passes, and a row named `other` with no `release:` is still refused naming the release

### Requirement: `deployment/FR-2215` - an instance converge never puts an empty database behind kept secrets

An instance converge SHALL keep an existing `/etc/NAME/NAME.env` and every secret in it, and when that file exists and the platform cluster holds no database of the instance's derived name it SHALL stop before any database or account step, naming the database it expected and the command that lists the cluster's databases, so adopting a hand-installed instance never loses its data.

#### Scenario: an adopted env file without its database stops the converge {#deployment/FR-2215/S1}
- **GIVEN** an instance `axonnstage` whose `/etc/axonnstage/axonnstage.env` exists and a cluster with a database `axonn_staging` and none named `axonnstage_prod`
- **WHEN** `mix host.converge --instance axonnstage` runs
- **THEN** it fails naming `axonnstage_prod` before any database is created and the env file is unchanged

#### Scenario: an adopted instance with its database converges {#deployment/FR-2215/S2}
- **GIVEN** the instance of S1 after `axonn_staging` is renamed `axonnstage_prod`
- **WHEN** `mix host.converge --instance axonnstage` runs
- **THEN** it passes, the env file's secrets are unchanged, and the database keeps its rows

#### Scenario: a first converge of a new instance creates its state {#deployment/FR-2215/S3}
- **GIVEN** an instance row with no env file and no database on the host
- **WHEN** `mix host.converge --instance NAME` runs
- **THEN** it generates the env file and creates the database, as a first production converge does

### Requirement: `deployment/FR-418` - a landing on the mirror's main starts the product canary on the host

A repository row marked `canary: true` SHALL get, on its mirror, a `post-receive` hook that, when a push moves `refs/heads/main`, writes the new sha to `lagrange-canary-request` in the mirror by a rename and returns at once, whatever else the hook does (a forward row keeps its forwarding, `deployment/FR-303`). The prepush account's `lagrange-canary.path` SHALL watch that file and start the oneshot `lagrange-canary.service`, which SHALL run `lagrange-canary MIRROR` once: it reads the newest sha in the request, runs `mix lagrange.canary --landed SHA --host` (`testing/FR-295`) in a worktree of that sha inside the heavy-run hold, and removes the request only if it still names that sha. A landing during a run SHALL cause one more run at the newest sha, and shas between SHALL be built by no run. A push to any other ref SHALL start nothing. A second converge SHALL change nothing.

#### Scenario: a landing starts one canary run {#deployment/FR-418/S1}
- **GIVEN** a converged host whose mirror row is marked `canary: true`
- **WHEN** a push moves the mirror's `main` to a new sha
- **THEN** `lagrange-canary-request` names that sha, the path unit starts `lagrange-canary.service` once, and the run builds that sha

#### Scenario: two landings during a run build only the newest {#deployment/FR-418/S2}
- **GIVEN** a canary run in progress at sha A
- **WHEN** `main` moves to B and then to C before it ends
- **THEN** the run at A ends, one run at C follows, and no run builds B

#### Scenario: another ref starts nothing {#deployment/FR-418/S3}
- **GIVEN** a converged host
- **WHEN** a push moves `refs/heads/lane/x` or a tag and not `main`
- **THEN** no request file is written and no unit starts

#### Scenario: a second converge changes nothing {#deployment/FR-418/S4}
- **GIVEN** a host converged once with a `canary: true` row that also has `forward:`
- **WHEN** it converges again
- **THEN** the converge reports no change, and a push still forwards to the row's URL and writes the request

### Requirement: `deployment/FR-419` - the canary result is a verdict row that names the product, the sha and the failed step, and Axonn is never built on the host

`lagrange-canary` SHALL end each run by appending one row of gate `canary` to the host verdict stream (`deployment/FR-359`) for the landed sha, with `repo=lagrange`, the run's log path, and `failed=PRODUCT:STEP,...` listing every failed step of every product. The host run builds the products the canary file does not declare blocking (`testing/FR-295`). The row SHALL be `warned` when a product failed or could not be fetched, and `ok` otherwise; it is never `red`, because no product the host builds blocks a push. A run killed before its end SHALL be `lost` at the next boot as any run is. The host run (`--host`) SHALL skip every product named in the host's never-built list, which holds `axonn` and no key or value of the canary file can empty, before it fetches, clones, mirrors or builds anything: no Axonn source, mirror or key SHALL exist on the host for the canary, and the log SHALL name the skipped product.

#### Scenario: a failing product is named in a warned row {#deployment/FR-419/S1}
- **GIVEN** a landed sha at which the non-blocking product `reelsberry` fails its `precommit` step
- **WHEN** the canary run ends
- **THEN** the stream holds a `canary` row for that sha with status `warned` and `failed=reelsberry:precommit`, and `lagrange-verdicts --follow` prints it

#### Scenario: healthy products give an ok row {#deployment/FR-419/S2}
- **GIVEN** a landed sha at which every non-skipped product passes
- **WHEN** the canary run ends
- **THEN** the row's status is `ok` and it holds no `failed` list

#### Scenario: a blocking product is not rebuilt on the host {#deployment/FR-419/S3}
- **GIVEN** a canary file naming the blocking product `example` and a landed sha
- **WHEN** the canary run ends
- **THEN** the log holds no line for `example`, the row has no `example` entry in `failed`, and the row is never `red`

#### Scenario: Axonn is skipped by name before any fetch {#deployment/FR-419/S4}
- **GIVEN** a canary file naming `axonn`, `reelsberry` and `example`, and a recording `git` on the path
- **WHEN** the host canary runs
- **THEN** the record holds no call that names Axonn's url, no directory for it exists under the run's canary directory, the log says `axonn: skipped on the host`, and a canary file that tries to set a key that re-enables it changes nothing

#### Scenario: a product that cannot be fetched is named {#deployment/FR-419/S5}
- **GIVEN** a landed sha and a non-blocking product whose url does not answer
- **WHEN** the canary run ends
- **THEN** the row is `warned` with `failed=reelsberry:fetch`

### Requirement: `deployment/FR-2310` - an alter or constraint on a table the migration creates is additive

The migration classifier of `deployment/FR-072` SHALL read a `modify` inside `alter table(T)` and a `create constraint(T, ...)` as additive when `T` is created by a plain `create table`, with no `prefix`, earlier in the same forward body, as `deployment/FR-383` does for row level security. A non-concurrent `create index` or `create unique_index` SHALL stay additive on any table. The same `modify` or constraint on any other table, on a table made by `create_if_not_exists`, made after the operation, or named with a `prefix`, SHALL keep its category, and `remove` SHALL stay a drop on every table.

#### Scenario: a generated versions table with a later foreign key is additive {#deployment/FR-2310/S1}
- **GIVEN** a migration whose `up/0` or `change/0` creates `widgets_versions`, creates `widgets`, then runs `alter table(:widgets_versions) do modify :version_source_id, references(:widgets) end`, `create constraint` on `widgets_versions` and a `create index` on it
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: a modify on an existing table stays a narrowing {#deployment/FR-2310/S2}
- **GIVEN** the same `alter` and constraint on a table the migration did not create
- **WHEN** it is classified
- **THEN** the `modify` is `narrow_type` and the constraint is unclassifiable

#### Scenario: a table that was not created before does not count {#deployment/FR-2310/S3}
- **GIVEN** the `alter` ahead of the `create table`, after a `create_if_not_exists`, or naming a `prefix` the create did not
- **WHEN** it is classified
- **THEN** the `modify` is `narrow_type`

#### Scenario: remove on a created table is still a drop {#deployment/FR-2310/S4}
- **GIVEN** a migration that creates `widgets_versions` and then runs an `alter` holding `remove`, `modify` and `add`
- **WHEN** it is classified
- **THEN** the `remove` is a drop, and the `modify` and the `add` are additive

### Requirement: `deployment/FR-364` - a host that sends mail runs a send-only relay that signs each product's mail

A host whose vars set `lagrange_mail: true` SHALL run Postfix and
OpenDKIM as services that start at boot. Postfix SHALL accept mail
only on a loopback submission port, only after a login, and SHALL
accept from a product's login only a sender in that product's
`mail_domain`; it SHALL accept no mail from outside the host and SHALL
not relay for a local account without a login. Each product row with a
`mail_domain` SHALL have its own login, whose password the converge
generates once into the host's secrets directory and writes into that
product's release environment, and its own DKIM key, generated once on
the host into the secrets directory and never printed. Every message
from a product's domain SHALL leave with a DKIM signature of that
domain. The host's alerting SHALL fire when Postfix or OpenDKIM is not
running, or when a deferred message is older than one hour, naming the
service or the recipient domain and the count, and never an address;
it SHALL resolve when the cause is gone. A second converge SHALL
report no change and SHALL keep each key and password. A host that
does not set `lagrange_mail` SHALL get none of it.

#### Scenario: a product sends signed mail {#deployment/FR-364/S1}
- **GIVEN** a host with `lagrange_mail: true`, a row `demo` with `mail_domain: demo.test`, and a relay host that captures what it receives
- **WHEN** it is converged twice, and a message from `noreply@demo.test` is submitted on the loopback port with `demo`'s login from the release environment
- **THEN** the captured message carries a `DKIM-Signature` with `d=demo.test` that verifies against the public key the role wrote, the second converge reports `changed=0`, and the key and the password hold the bytes the first converge wrote

#### Scenario: a product cannot send as another or without a login {#deployment/FR-364/S2}
- **GIVEN** the host of S1 with a second row `shop` and `mail_domain: shop.test`
- **WHEN** `shop`'s login submits a message from `noreply@demo.test`, a local account submits one with no login, and a connection to ports 25 and 587 is attempted on the host's public address
- **THEN** both submissions are refused and nothing is queued, and both connections are refused

#### Scenario: the relay stops or mail is stuck {#deployment/FR-364/S3}
- **GIVEN** a converged host with the role
- **WHEN** Postfix is stopped and the alerting check runs, then Postfix starts with a message to an unreachable domain deferred for more than an hour and the check runs again
- **THEN** the first alert names Postfix, the second names the recipient domain and the count and holds no address, and both resolve once Postfix runs and the queue is empty

#### Scenario: a host without the role {#deployment/FR-364/S4}
- **GIVEN** a host whose vars do not set `lagrange_mail`
- **WHEN** it is converged
- **THEN** no Postfix or OpenDKIM package, unit, key or alert check exists on it, and no release environment holds a relay login

### Requirement: `deployment/FR-365` - `mix host.mail_records` prints and checks the DNS records each mail domain needs

`mix host.mail_records` SHALL print, for each product row with a
`mail_domain` on the host the inventory names, the SPF mechanism that
admits the host's addresses, the DKIM TXT record at
`<selector>._domainkey.<domain>` holding the public key the host holds,
a starting DMARC record for a domain that has none, and the reverse
name the host's addresses need, which SHALL equal the relay's host
name. It SHALL then look each record up in DNS and name each one that
is missing or differs, exiting non-zero when any does and zero when
none does. It SHALL change nothing on the host or in DNS and SHALL
print no private key.

#### Scenario: the records a domain needs {#deployment/FR-365/S1}
- **GIVEN** a host with the role, a row `demo` with `mail_domain: demo.test`, and an address `203.0.113.7`
- **WHEN** `mix host.mail_records` runs
- **THEN** it prints `ip4:203.0.113.7` for `demo.test`'s SPF, a `lagrange._domainkey.demo.test` TXT record holding the host's public key, `v=DMARC1; p=none` for `_dmarc.demo.test`, and the reverse name for `203.0.113.7`, and its output holds no `PRIVATE KEY`

#### Scenario: DNS that does not match {#deployment/FR-365/S2}
- **GIVEN** DNS whose SPF for `demo.test` lacks the host's address and whose DKIM record holds another key
- **WHEN** `mix host.mail_records` runs
- **THEN** it names the SPF record and the DKIM record as differing and exits 1, and once DNS holds both it exits 0

### Requirement: `deployment/FR-2635` - the share walk does not enter a deep directory that is already shared

The `loop_host` role's sharing task (`deployment/FR-414`) SHALL apply the unshared test to every entry the account owns
at most three levels below the shared directory. It SHALL NOT enter a directory three or more levels below the shared
directory that is in the loop group, is set-group-ID and has every group bit its owner has; a directory below that one
SHALL NOT be read. A directory deeper than two levels that fails any of those SHALL be entered, repaired and walked as
before. The guard and each repair SHALL skip the same directories, so a converge on a settled host reads the top three
levels and the directories that are not shared.

#### Scenario: a settled deep directory is not entered {#deployment/FR-2635/S1}
- **GIVEN** a converged host with pool users and, below the checkout, a directory `a/b` in the loop group with mode `2775` holding a file `c` of mode `0644`
- **WHEN** the loop play converges
- **THEN** `c` keeps mode `0644`, and the sharing task reports `ok`

#### Scenario: an unshared deep directory is entered and repaired {#deployment/FR-2635/S2}
- **GIVEN** the host of S1 where `a/b` has mode `0755`
- **WHEN** the loop play converges
- **THEN** `a/b` has mode `2775`, `c` has mode `0664`, and the sharing task reports `changed`

### Requirement: `deployment/FR-2636` - a lane-gate claim-lock waiter backs off

A waiter of the lane-gate claim lock (`deployment/FR-1939`) that finds the lock held SHALL nap between tries, the first
nap 0.1 s, each next one twice the last up to 2 s, each with a random extra of up to half its length. It SHALL give up
with the busy exit of `deployment/FR-1939` once 360 s have passed since its first try.

#### Scenario: a waiter on a held lock naps longer each try {#deployment/FR-2636/S1}
- **GIVEN** a claim lock held by a live process for about 6 s, and a `sleep` on `PATH` that logs each nap while the lock names that process
- **WHEN** a bundle arrives for `precommit`
- **THEN** the entry runs the gate once the lock is free, it logged at most 10 naps, the first under 0.2 s and none over 3 s, and each nap below 2 s is followed by a longer one

### Requirement: `deployment/FR-9365` - the health jobs of the loop host read only what changed

`lagrange-agent-share-access` SHALL keep a stamp per session tree under its run directory, taken before a walk and
kept only when every grant of the tree succeeded. A tree with no stamp, or whose last whole walk is a day old, SHALL
get the whole walk; any other pass SHALL touch only the directories and files changed since the stamp. The collector
SHALL count the commits of a loop checkout that its mirror lacks (`deployment/FR-2767`) again only when its `HEAD` or a
ref under `refs/remotes/origin` moved. With `LAGRANGE_MIX_COMMITTED=1`, `lagrange-mix` SHALL run the loop's own VM on
the tree of `HEAD` and SHALL NOT read the work tree. The health pass SHALL set it and SHALL run at
IOSchedulingClass=idle, and its timer SHALL start it `lagrange_health_every` after its last run ended. The tag `health`
of the loop play SHALL select the health pass, the disk keeper and the `mix` shim alone, beside the `always` tasks. On
a host with no check host that still has the `mix` shim of an earlier converge, the converge SHALL write the shim of its
own commit there, and SHALL make none where there is none.

#### Scenario: a later grant touches only what changed {#deployment/FR-9365/S1}
- **GIVEN** a session tree one pass granted
- **WHEN** a pass runs with nothing changed, one after a new directory with a record, one after an old record was written again, one with an account added, and one when the last whole walk is a day old
- **THEN** they touch nothing, the changed directories and the new record, the old record, the added account's whole tree alone, and the whole tree

#### Scenario: a failed grant is tried again {#deployment/FR-9365/S2}
- **GIVEN** a tree whose grant failed
- **WHEN** the next pass runs and `setfacl` works
- **THEN** it grants the whole tree

#### Scenario: an unmoved checkout is not counted again {#deployment/FR-9365/S3}
- **GIVEN** the checkouts of `deployment/FR-2767/S1` and a `git` that logs each call
- **WHEN** the collector runs twice, then once more after a ref of the mirror moved
- **THEN** the second run writes the same lines and runs no `rev-list`, and the third runs one

#### Scenario: the pass does not read the work tree {#deployment/FR-9365/S4}
- **GIVEN** a checkout with staged and untracked files
- **WHEN** `mix lagrange.loop health` runs through `lagrange-mix` with `LAGRANGE_MIX_COMMITTED=1`
- **THEN** no `git add` runs, and the VM runs on the build of the tree of `HEAD`

#### Scenario: the pass is paced from its end at idle I/O {#deployment/FR-9365/S5}
- **GIVEN** the role's variables
- **WHEN** `health.yml` converges
- **THEN** the timer holds `OnUnitInactiveSec=2min` and no `OnUnitActiveSec`, and the service holds `IOSchedulingClass=idle` and `LAGRANGE_MIX_COMMITTED=1`

#### Scenario: the health tag selects the health jobs alone {#deployment/FR-9365/S6}
- **GIVEN** the loop play
- **WHEN** it lists its tasks under `--tags health`
- **THEN** beside the `always` tasks it lists the shim's copy, the health pass and the disk keeper, and nothing else

#### Scenario: a shim left without a check host is renewed {#deployment/FR-9365/S7}
- **GIVEN** a host with no check host, once with no shim and once with an old one, and a host with a check host
- **WHEN** `left_mix.yml` converges under `--tags health`
- **THEN** the first gets no shim, the second gets the shim of the converge's commit, and the third is left to `nobuild.yml`

### Requirement: `deployment/FR-370` - the loop host runs a lane's precommit in a seat of its own

The `loop_host` role SHALL install a lane-gate entry that takes a working tree over SSH as a git bundle against a commit the host's mirror holds, checks it out in a clone of its own, and runs the product's commit gate in a unit of `lagrange-runs.slice` (`deployment/FR-349`), never in `prepush.slice`. The entry SHALL refuse with exit status 75, naming the holders, when every lane-gate seat the role declares is taken or the host's idle cores are fewer than the role's floor. It SHALL stream the gate's output, return the gate's exit status and leave the clone without the lane's tree once the run ends. A second converge SHALL report no change.

#### Scenario: the entry and its seats are written once {#deployment/FR-370/S1}
- **GIVEN** a loop host row with two lane-gate seats
- **WHEN** the role converges twice
- **THEN** the entry and both seats' clones exist, and the second converge reports no change

#### Scenario: a lane's tree runs in the runs slice {#deployment/FR-370/S2}
- **GIVEN** a bundle of a tree with one uncommitted edit over a commit the mirror holds
- **WHEN** the entry runs it
- **THEN** the gate runs on that tree in a unit whose `Slice` is `lagrange-runs.slice`, its output is streamed, its exit status is returned, and the seat's clone no longer holds the edit afterwards

#### Scenario: full seats and a busy host refuse {#deployment/FR-370/S3}
- **GIVEN** both seats held, and again one seat free with fewer idle cores than the floor
- **WHEN** a third tree arrives
- **THEN** the entry exits 75 naming the holders, or the idle cores and the floor, and starts nothing

#### Scenario: an unknown base is refused {#deployment/FR-370/S4}
- **GIVEN** a bundle over a commit the mirror does not hold
- **WHEN** the entry receives it
- **THEN** it exits non-zero naming the missing commit and starts nothing

### Requirement: `deployment/FR-9344` - each pool user gets an engine of its own

Role `loop_host` SHALL linger the loop owner and each pool user, SHALL give
each pool user a subordinate id range after the owner's that overlaps no
other, and SHALL set up a rootless engine for each pool user as it does for
the owner, so a turn as a pool user finds `/run/user/UID/docker.sock`.

#### Scenario: each pool user gets a range of its own {#deployment/FR-9344/S1}
- **GIVEN** the owner holding a range and two pool users holding none
- **WHEN** the role converges
- **THEN** each pool user gets a range of 65536 after the owner's, in subuid and in subgid

#### Scenario: each loop account lingers {#deployment/FR-9344/S2}
- **GIVEN** the owner and two pool users
- **WHEN** the role converges
- **THEN** `loginctl enable-linger` runs for the owner and each pool user

#### Scenario: each pool user gets the engine setup {#deployment/FR-9344/S3}
- **GIVEN** the role's engine tasks
- **WHEN** they are read
- **THEN** the engine setup runs for each pool user, then for the owner

### Requirement: `deployment/FR-413` - a loop host declares the canary products it builds

The `loop_host` role MAY take `lagrange_loop_canary_products`, a list of product names, and SHALL write it into each account's `prepush.env` as `PREPUSH_CANARY_PRODUCTS`, comma-joined; `lagrange-prepush` SHALL set `LAGRANGE_CANARY_PRODUCTS` from it for the run. The loop rows check SHALL refuse, naming the variable, a value that is not a list of names. The role SHALL NOT write the line, and `lagrange-prepush` SHALL NOT set the variable, when the list is not declared, so the canary builds every product (`testing/FR-1300`). A declared empty list builds only in-repo products. The role stores no source address and no credential for a product.

#### Scenario: the list reaches the run {#deployment/FR-413/S1}
- **GIVEN** `lagrange_loop_canary_products: [reelsberry]`
- **WHEN** the role renders `prepush.env` and a prepush unit starts
- **THEN** the file holds `PREPUSH_CANARY_PRODUCTS=reelsberry` and the stub `mix` sees `LAGRANGE_CANARY_PRODUCTS=reelsberry`

#### Scenario: no declaration, no variable {#deployment/FR-413/S2}
- **GIVEN** `lagrange_loop_canary_products` is not set
- **WHEN** the role renders `prepush.env` and a prepush unit starts
- **THEN** the file holds no `PREPUSH_CANARY_PRODUCTS` line and the stub sees no `LAGRANGE_CANARY_PRODUCTS`

#### Scenario: a list that is not names is refused {#deployment/FR-413/S3}
- **GIVEN** `lagrange_loop_canary_products: "reelsberry"`
- **WHEN** the loop rows check runs
- **THEN** it refuses naming `lagrange_loop_canary_products`

### Requirement: `deployment/FR-289` — the drift summary names the tree it checked

The drift summary SHALL record the commit of the tree it checked and the Lagrange ref of that tree's lock. The host status SHALL report a summary whose commit differs from the build tree's current commit as a pending check, a warning, whatever its findings.

#### Scenario: the summary names its tree {#deployment/FR-289/S1}
- **GIVEN** a git tree at commit C whose `mix.lock` pins Lagrange at ref R
- **WHEN** the summarizer writes the summary
- **THEN** the summary holds `tree: C` and `lagrange: R`

#### Scenario: a summary of an older tree {#deployment/FR-289/S2}
- **GIVEN** a summary with findings whose tree is C, and a build tree now at D
- **WHEN** the status runs
- **THEN** it prints a `warn drift` line naming C and D and does not fail on drift

### Requirement: `deployment/FR-290` — a build tree change starts the drift check

The drift role SHALL install a path unit that starts the drift service when the build tree's `.git/HEAD` changes.

#### Scenario: the path unit {#deployment/FR-290/S1}
- **GIVEN** the drift role's units
- **WHEN** they are rendered for a product
- **THEN** a `.path` unit watches `<tree>/.git/HEAD` and names the drift service as its unit

### Requirement: `deployment/FR-1496` - a green landing of main deploys the product

A product whose `.gatehouse.exs` sets `land: [deploy: [host: ALIAS]]` SHALL
be deployed to ALIAS when its mirror on the CI host receives a `main` head
whose tree has a recorded green prepush. The mirror's `post-receive` hook
SHALL only write a deploy request and return. A unit of the loop account
SHALL run `mix host.deploy --host ALIAS` for that sha in the product's
checkout, one deploy at a time per product, a newer request superseding a
queued one. Each request SHALL end in one verdict row, `deployed`, `failed`
(naming the step and the log's last lines) or `skipped` (naming the
reason), and one message on the operator's notice channel. A head with no
recorded green prepush SHALL NOT be deployed.

A product whose `.gatehouse.exs` sets `land: [deploy: [staging: "SCRIPT"]]`
SHALL instead run SCRIPT in the clone at each landed `main` head, with no
green prepush asked, on the host that serves its staging; a host that serves
none SHALL end the request in a `skipped` row (owner, 2026-12-23: staging
ships every landing without checks).

#### Scenario: a green main is deployed {#deployment/FR-1496/S1}
- **GIVEN** a product with `land: [deploy: [host: "prod"]]` and a fake `mix host.deploy` that records its argv
- **WHEN** its mirror receives a `main` head whose tree has a recorded green prepush
- **THEN** the hook returns before the deploy runs, the deploy runs once with `--host prod` at that sha, and the verdict stream gains one `deployed` row with the sha

#### Scenario: a head with no green prepush is not deployed {#deployment/FR-1496/S2}
- **GIVEN** the same product
- **WHEN** its mirror receives a `main` head whose tree has no recorded green prepush
- **THEN** no deploy runs and the verdict stream gains one `skipped` row naming the missing prepush

#### Scenario: a landing on a staging product ships with no checks {#deployment/FR-1496/S3}
- **GIVEN** a product with `land: [deploy: [staging: "ship.sh"]]` on a host that serves staging
- **WHEN** its mirror receives a `main` head with no recorded green prepush
- **THEN** `ship.sh` runs once at that sha and the verdict stream gains one `deployed` row, or a `failed` row when the script fails

### Requirement: `deployment/FR-266` — a gateway switch takes effect or fails

The gateway switch SHALL point the gateway's `current` link at the locked release, replacing the link itself, and SHALL fail without restarting the gateway when `current` does not resolve to the locked release afterwards. Its success line SHALL name the release `current` resolves to.

#### Scenario: current already points at an older release {#deployment/FR-266/S1}
- **GIVEN** a gateway root whose `current` is a link to the directory `1.10.0-aaaa`, and a locked release `1.12.1-bbbb`
- **WHEN** the switch runs
- **THEN** `current` resolves to `1.12.1-bbbb`, and `1.10.0-aaaa` holds no `current.new`

#### Scenario: a link that does not move {#deployment/FR-266/S2}
- **GIVEN** a gateway root where replacing `current` leaves it on the old release
- **WHEN** the switch runs
- **THEN** it exits non-zero, names both releases, and does not restart the gateway unit

### Requirement: `deployment/FR-267` — a product deploys with no host script of its own

A product that ships no `ops/host` scripts SHALL deploy, roll back, switch its gateway and run its host graders through the framework's tasks. Before anything is built, a push deploy SHALL converge the roles the product's manifests tag `runtime`, or the tags the product's `push_tags` names when it names any, from the commit being deployed. A failed converge SHALL stop the deploy before anything is built.

#### Scenario: a product with no host scripts {#deployment/FR-267/S1}
- **GIVEN** a product checkout with no `ops/host` directory
- **WHEN** the operator runs `mix host.deploy`, `mix host.gateway`, `mix host.rollback` and `mix host.graders`
- **THEN** each runs the framework's script for that product

#### Scenario: the runtime roles converge before the build {#deployment/FR-267/S2}
- **GIVEN** a product whose host declaration names no `push_tags`
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the roles tagged `runtime` converge on that host before the build, and a converge that fails stops the deploy with the serving release untouched

#### Scenario: a product overrides the tags {#deployment/FR-267/S3}
- **GIVEN** a product whose host declaration names `push_tags: ~w(browser toolchain)`
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the converge runs with `browser,toolchain` and not `runtime`

### Requirement: `deployment/FR-268` — a deploy upgrades a gateway its release needs

lagrange_hosting SHALL declare a `before_cutover` deploy step (`deployment/FR-273`) that compares the wire versions of the release about to serve and the running gateway. When they share none, it SHALL switch the gateway to the locked release (`deployment/FR-266`) and fail unless the gateway serves afterwards. When they share one, it SHALL restart nothing.

#### Scenario: the new release needs a newer gateway {#deployment/FR-268/S1}
- **GIVEN** a running gateway that speaks wire 2 and 1, and a release that speaks only 3
- **WHEN** the deploy runs
- **THEN** the gateway is switched and probed before the cutover, and the release is served

#### Scenario: the gateway switch fails {#deployment/FR-268/S2}
- **GIVEN** a release that needs a newer gateway whose probe sandbox does not start
- **WHEN** the deploy runs
- **THEN** it stops before the cutover, and the previous release still serves

### Requirement: `deployment/FR-269` — every script a host task runs is executable

Every script that a host task runs directly SHALL carry the executable bit in the package. The package's suite SHALL fail when one does not.

#### Scenario: a script loses its executable bit {#deployment/FR-269/S1}
- **GIVEN** `gateway-switch.sh` committed with mode 100644
- **WHEN** the package's suite runs
- **THEN** a test fails naming the script

### Requirement: `deployment/FR-270` — a declared guest product passes the converge guard

The converge guard SHALL count a product the inventory declares as a guest as listed, and SHALL stop on a product the inventory neither lists, declares as a guest, nor removes.

#### Scenario: a guest product on the host {#deployment/FR-270/S1}
- **GIVEN** a host with `/opt/reelsberry` marked as a product, and an inventory that declares `reelsberry` under `lagrange_host_guests`
- **WHEN** the platform role converges
- **THEN** the guard passes

#### Scenario: an undeclared product on the host {#deployment/FR-270/S2}
- **GIVEN** the same host and an inventory that does not name `reelsberry`
- **WHEN** the platform role converges
- **THEN** the guard stops the converge and names `reelsberry`

### Requirement: `deployment/FR-271` — the tenant connection budget covers the sandbox ceiling

The converge SHALL refuse a budget where the host's sandbox ceiling, times the server connections each sandbox database's pool may hold, plus the reserved connections, exceeds the tenants cluster's `max_connections`. The refusal SHALL name the three numbers and the largest pool size that fits.

#### Scenario: a budget the sandboxes can overrun {#deployment/FR-271/S1}
- **GIVEN** a sandbox ceiling of 64, a per-sandbox pool of 5, 10 reserved connections and a tenants `max_connections` of 180
- **WHEN** the databases role converges
- **THEN** it refuses and names 64, 5, 10, 180 and a fitting pool size of 2

#### Scenario: a budget that fits {#deployment/FR-271/S2}
- **GIVEN** a sandbox ceiling of 64, a per-sandbox pool of 2, 10 reserved connections and a tenants `max_connections` of 180
- **WHEN** the databases role converges
- **THEN** the preflight passes

### Requirement: `deployment/FR-272` — the health check does not collide with the serving node

The cutover's health check SHALL reach the serving release from a node that takes no listen port the serving release holds.

#### Scenario: a serving release with a fixed distribution port {#deployment/FR-272/S1}
- **GIVEN** a serving release that listens on a fixed distribution port
- **WHEN** the health check runs
- **THEN** it reports the release's answer, not `eaddrinuse`

### Requirement: `deployment/FR-273` — an extension declares a step a deploy runs before the cutover

A package's or product's roles manifest MAY name `before_cutover` deploy steps. A deploy, and a rollback, SHALL run every declared step after the build and before the serving release changes, as root under the deploy lock it holds, in manifest order (kernel, registered extensions, libraries, product), each told the product and the release about to serve. A step that exits non-zero SHALL stop the deploy before the cutover with the serving release untouched. `deploy.sh` SHALL name no package's step.

#### Scenario: a declared step runs before the cutover {#deployment/FR-273/S1}
- **GIVEN** a registered extension whose manifest names a `before_cutover` step
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the step runs after the build and before the activate, with the release directory it is about to serve

#### Scenario: a failing step stops the deploy {#deployment/FR-273/S2}
- **GIVEN** a declared `before_cutover` step that exits 1
- **WHEN** the deploy runs
- **THEN** it stops naming the step, and the activate does not run

#### Scenario: a step takes the lock the deploy holds {#deployment/FR-273/S3}
- **GIVEN** a deploy holding the lock for its commit
- **WHEN** a step runs a script that takes the deploy lock
- **THEN** that script proceeds under the held lock, and the same script run outside a deploy while one holds the lock is refused

### Requirement: `deployment/FR-482` - a lane-gate run can be started detached

`lagrange-lane-gate REPO GATE --detach < BUNDLE` SHALL keep the bundle in a
new run directory named by a run id under the logs directory, start the
entry for `REPO GATE` with that bundle as a `systemd --user` unit of its
own, and wait until that entry has printed its seat line or ended. It SHALL
then print what that entry printed and, once it started or joined a run,
`lane-gate: run ID of REPO detached`, and exit 0; an entry that refused
SHALL make it exit with that entry's status.

The detached entry SHALL claim, join and run as an attached one
(`deployment/FR-370`, `deployment/FR-447`, `deployment/FR-448`), with its
output, its run's log and its exit kept in the run directory. It SHALL
count as a client that never leaves, so `deployment/FR-446` never stops its
run, and the run's wall time SHALL still stop it. An entry started without
`--detach` SHALL behave as before.

#### Scenario: a detach returns while the gate runs {#deployment/FR-482/S1}
- **GIVEN** a prepush gate that prints a line and runs for 10 s
- **WHEN** a bundle is sent with `--detach`
- **THEN** the entry exits 0 before the gate ends, having printed the seat line and `lane-gate: run ID of demo detached`, and the run directory later holds the gate's whole output and exit 0

#### Scenario: a detached run has no client to lose {#deployment/FR-482/S2}
- **GIVEN** `LANE_GATE_ORPHAN_S=0`, `LANE_GATE_POLL_S=1` and a gate that runs for 4 s and exits 3
- **WHEN** the run is started with `--detach` and its client is gone
- **THEN** the seat's unit is never stopped, the run ends with exit 3 and the seat is free

### Requirement: `deployment/FR-483` - a detached run is attached to and asked by its id

`lagrange-lane-gate REPO attach ID` SHALL print the run's state line, copy
the run's log from its start to its standard output as it grows, print the
state line again once the run ended and exit with the run's status.
`lagrange-lane-gate REPO status ID` SHALL print the state line and exit 0.
The state line SHALL read `lane-gate: run ID of REPO, gate GATE, tree TREE,
STATE`, with STATE `running`, `exit N` once the run ended, or `lost` when
its entry is gone without an exit, and TREE `-` until the bundle was read.
An attach of a lost run SHALL exit 75. An id with no run directory SHALL be
refused with exit 2. An attach whose own client leaves SHALL end without
touching the run. A detach SHALL remove run directories older than 7 days.

#### Scenario: an attach follows a running run to its end {#deployment/FR-483/S1}
- **GIVEN** a detached run of tree T whose gate prints `first`, runs 4 s, prints `last` and exits 5
- **WHEN** `attach ID` is run 1 s after the detach
- **THEN** it prints the state line with `gate prepush, tree T, running`, then `first` and `last`, then the state line with `exit 5`, and exits 5

#### Scenario: status reads a run's state {#deployment/FR-483/S2}
- **GIVEN** a detached run whose gate runs 3 s and exits 0
- **WHEN** `status ID` is asked while it runs, after it ended, and for an unknown id
- **THEN** it prints `running`, then `exit 0`, each exiting 0, and refuses the unknown id with exit 2

### Requirement: `deployment/FR-274` — a deploy step may run after the build

A roles manifest MAY name `after_build` deploy steps (`deployment/FR-273`). A deploy SHALL run each one as the build account in the build checkout, after the product release is built and before any `before_cutover` step, told the product and the built release's directory. A step that exits non-zero SHALL stop the deploy before the cutover with the serving release untouched.

#### Scenario: an after-build step sees the built release {#deployment/FR-274/S1}
- **GIVEN** a registered extension whose manifest names an `after_build` step
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the step runs as the build account after the build, with the built release's directory, and before the extension's `before_cutover` steps

#### Scenario: a failing after-build step {#deployment/FR-274/S2}
- **GIVEN** a declared `after_build` step that exits 1
- **WHEN** the deploy runs
- **THEN** it stops naming the step, and the activate does not run

### Requirement: `deployment/FR-275` — a package declares the host commands it adds

A roles manifest MAY name host commands, each a name and a script in the package. `mix host.run NAME` SHALL run the declared script on the product's host as root with the product named, and SHALL report the names the registered manifests declare when `NAME` is none of them. A command name two manifests declare SHALL be refused when the manifests are read.

#### Scenario: a declared command runs on the host {#deployment/FR-275/S1}
- **GIVEN** a registered extension whose manifest declares the command `gateway`
- **WHEN** the operator runs `mix host.run gateway --dry-run`
- **THEN** the ssh line runs that package's script as root with `LAGRANGE_PRODUCT` set

#### Scenario: an unknown command {#deployment/FR-275/S2}
- **GIVEN** registered manifests that declare only `gateway`
- **WHEN** the operator runs `mix host.run nope`
- **THEN** it exits non-zero, names `gateway`, and connects to no host

### Requirement: `deployment/FR-276` — the host toolkit names no package

The host toolkit's library and scripts SHALL name no other package's unit, release, binary or path; what a package runs on the host comes from its manifest. The units a deploy's log window reads SHALL be the product's own and the units the registered manifests declare.

#### Scenario: a package unit in the log window {#deployment/FR-276/S1}
- **GIVEN** a registered manifest that declares the unit `ex-sandbox-gateway.service`, and a product whose manifests declare none
- **WHEN** the log window's units are read for each
- **THEN** the first holds the product's units and `ex-sandbox-gateway.service`, the second only the product's

#### Scenario: a package name creeps into the toolkit {#deployment/FR-276/S2}
- **GIVEN** a line naming `ex_sandbox` added to the host toolkit's scripts
- **WHEN** the package's suite runs
- **THEN** a test fails naming the file and line

### Requirement: `deployment/FR-9342` - a converge refuses a pin its source does not hold before any host step

Before any host step, in every mode including `--check` and `--dry-run`,
`mix host.converge` SHALL ask the source of the `lagrange` pin of `mix.lock`
whether it holds the pinned commit: a local path with `git cat-file`, a URL with
`git ls-remote` and, when no ref the source lists names the commit, a shallow
fetch of that commit into a scratch repository under `_build/lagrange/`. When
the source answers and does not hold the commit, the converge SHALL print one
`fail pin-source` row naming the source and the commit, run no
`ansible-playbook`, and exit non-zero. When it holds the commit, an
`ok pin-source` row SHALL name both and the converge goes on. A source that
does not answer SHALL give a `warn pin-source` row and SHALL NOT stop the
converge. A repository with no git `lagrange` pin SHALL skip the preflight.

#### Scenario: a source without the pinned commit runs no play {#deployment/FR-9342/S1}
- **GIVEN** a host repository whose `mix.lock` pins `lagrange` to a commit its source neither lists in `git ls-remote` nor serves by fetch
- **WHEN** `mix host.converge` runs with a fake runner
- **THEN** the output holds exactly one `fail` row, `fail pin-source URL does not hold the pin SHA`, the task exits non-zero, and the runner records no `ansible-playbook` call

#### Scenario: a source with the pinned commit runs the play {#deployment/FR-9342/S2}
- **GIVEN** the repository of S1 whose source lists the pinned commit, or serves it by fetch
- **WHEN** `mix host.converge` runs with a fake runner
- **THEN** the output holds `ok pin-source URL holds the pin SHA` and the runner records the play

### Requirement: `deployment/FR-9343` - a converge reruns a play that a transient host fault stopped

`mix host.converge` SHALL run `ansible-playbook` with `ANSIBLE_SSH_RETRIES` and
`ANSIBLE_TIMEOUT` set in its environment unless the caller's environment sets
them. When the play exits 4 (a host unreachable), or exits non-zero with output
that names a connection reset or a timeout waiting for the privilege escalation
prompt, the converge SHALL rerun the play, at most two times, printing before
each rerun a `retry` row that names the attempt, the exit status and the fault.
A play that exits non-zero without such a fault SHALL NOT be rerun. When the
third run still exits with a transient fault, the `fail converge` row SHALL name
the exit status, the number of runs and the fault.

#### Scenario: two unreachable runs then a clean one converge {#deployment/FR-9343/S1}
- **GIVEN** a fake runner whose play exits 4 twice and then 0
- **WHEN** `mix host.converge` runs
- **THEN** the runner records three plays, the output holds two `retry` rows naming the unreachable fault and `ok converge converged`

#### Scenario: a task failure fails at once {#deployment/FR-9343/S2}
- **GIVEN** a fake runner whose play exits 2 with output naming no transient fault
- **WHEN** `mix host.converge` runs
- **THEN** the runner records one play, no `retry` row prints and the task exits non-zero with `ansible-playbook exited 2`

#### Scenario: three unreachable runs fail with the fault named {#deployment/FR-9343/S3}
- **GIVEN** a fake runner whose play always exits 4
- **WHEN** `mix host.converge` runs
- **THEN** the runner records three plays, two `retry` rows print, and the `fail converge` row names exit 4, three runs and the unreachable fault

### Requirement: `deployment/FR-398` - the Caddyfile global options come from the inventory

The `loop_host` role SHALL render the Caddyfile's global options block from
`lagrange_serve_caddy_global`, ahead of the `import` of the site directory. The
variable SHALL accept only the keys `https_port` and `http_port` (integers 1 to
65535, different from each other), `auto_https` (`off`, `disable_redirects`,
`disable_certs` or `ignore_loaded_certs`), `default_sni` (a host name) and
`protocols` (a non-empty list of `h1`, `h2` and `h3`); `LagrangeHost.ServeEdge.check_global/1`
SHALL refuse any other key or a value outside these before any command runs,
naming the key. The block SHALL hold a line for each key that is set and SHALL be
absent when none is set, so the output with the variable unset SHALL equal the
output before this requirement.

#### Scenario: an unset variable renders today's Caddyfile {#deployment/FR-398/S1}

- GIVEN a loop host whose inventory does not set `lagrange_serve_caddy_global`
- WHEN the Caddyfile template is rendered
- THEN the text is the header line and the `import` line, byte for byte as before

#### Scenario: the keys render as global options {#deployment/FR-398/S2}

- GIVEN `https_port: 8443`, `auto_https: disable_redirects`, `default_sni: "edge.example.test"` and `protocols: [h1, h2]`
- WHEN the Caddyfile template is rendered
- THEN a global block before the `import` holds `https_port 8443`, `auto_https disable_redirects`, `default_sni edge.example.test` and `servers { protocols h1 h2 }`

#### Scenario: an unknown key or a bad value is refused {#deployment/FR-398/S3}

- GIVEN `lagrange_serve_caddy_global` with the key `admin` or with `https_port: 70000`
- WHEN `LagrangeHost.ServeEdge.check_global/1` runs
- THEN it returns an error that names the key and no file is written

### Requirement: `deployment/FR-399` - a held port refuses the converge

Before the role writes the Caddyfile or reloads Caddy, it SHALL check every port
the rendered configuration listens on (`https_port`, default 443, and
`http_port`, default 80). A port with no listener or one held by `caddy` SHALL
pass. A port held by another process SHALL refuse the converge with a finding
that names the port and the process, and the Caddyfile and the site files SHALL
stay as they were. The role SHALL write the Caddyfile only through
`caddy validate`, so an invalid text never replaces a working one.

#### Scenario: a port held by another process names the holder {#deployment/FR-399/S1}

- GIVEN `ss` reports `xray` listening on 443 and the configuration listens on 443
- WHEN `lagrange-serve-ports 443 80` runs
- THEN it exits 1 and prints a line naming port 443 and `xray`

#### Scenario: free ports and ports caddy holds pass {#deployment/FR-399/S2}

- GIVEN 80 is free and `caddy` holds 8443
- WHEN `lagrange-serve-ports 8443 80` runs
- THEN it exits 0 and prints nothing

#### Scenario: a refusal leaves the host's files alone {#deployment/FR-399/S3}

- GIVEN the check of S1 refuses
- WHEN the role's tasks are read in order
- THEN the port check comes before the task that writes the Caddyfile and before any reload, and the Caddyfile task validates the text with `caddy validate` before it replaces the file

### Requirement: `deployment/FR-400` - pruning removes only what the role wrote

The role SHALL remove a `*.caddy` file in the site directory only when it is not
a current row's site and its first line starts with `# Written by the loop_host
role`. Every other file in the directory SHALL be kept, and the converge output
SHALL name each kept file that is not the role's, as a warning that does not fail
the converge.

#### Scenario: a hand-made site survives {#deployment/FR-400/S1}

- GIVEN the site directory holds `shop.caddy` (header, no longer a row) and `old.example.test.caddy` (no header)
- WHEN `lagrange-serve-sites DIR` runs with no kept rows
- THEN `shop.caddy` is removed, `old.example.test.caddy` is untouched, and the output holds `removed` for the first and `kept-foreign` for the second

#### Scenario: a current row's site is not pruned {#deployment/FR-400/S2}

- GIVEN `shop.caddy` carries the header and `shop` is a serving row
- WHEN `lagrange-serve-sites DIR shop` runs
- THEN `shop.caddy` stays and the output is empty

### Requirement: `deployment/FR-401` - a static site can be an inventory row

A row of `lagrange_serve_static_sites` with `name`, `domains` (a non-empty list),
`root` (an absolute directory), and optionally `encode` (`gzip`, `zstd`) and
`header_remove` (header names) SHALL render to `NAME.caddy` in the site directory
as a site for all its `domains` with the root, the `encode` line, one
`header -NAME` line for each removed header and `file_server`, beginning with the
role's header line, and without basic auth. `LagrangeHost.ServeEdge.check_static/1`
SHALL refuse a missing key, a relative root, an unknown `encode` value, a name or
a domain that a serving row or another static row already uses. A hand-made file
at the target name that lacks the header SHALL stop the converge with a finding
naming the file unless the row sets `adopt: true`, in which case the role SHALL
first copy the old text to `NAME.caddy.pre-adopt` once.

#### Scenario: a static row renders a file server {#deployment/FR-401/S1}

- GIVEN a row with `domains: [a.example.test, b.example.test]`, `root: /srv/www/a`, `encode: [zstd, gzip]` and `header_remove: [Server]`
- WHEN its site template is rendered
- THEN the text begins with the role's header, holds `a.example.test, b.example.test {`, `root * /srv/www/a`, `encode zstd gzip`, `header -Server` and `file_server`, and holds no `basic_auth`

#### Scenario: a bad static row is refused {#deployment/FR-401/S2}

- GIVEN a static row with `root: www`, or with a domain a serving row already serves
- WHEN `LagrangeHost.ServeEdge.check_static/1` runs
- THEN it returns an error that names the row and the key

#### Scenario: a hand-made file is adopted only on request {#deployment/FR-401/S3}

- GIVEN `/etc/caddy/serve/a.caddy` exists without the header and a static row `a`
- WHEN the role's adopt logic runs without `adopt`, then with `adopt: true`
- THEN the first stops with a finding naming the file and changes nothing; the second leaves `a.caddy.pre-adopt` holding the old text and writes the row's site

### Requirement: `deployment/FR-342` - a cutover runs the gateway its release locks

A product release's build SHALL record the gateway release it locks. While the gateway unit is active, the before_cutover step SHALL switch the gateway to the release the release about to serve locks whenever the unit runs another one, whether or not their wire versions differ, and SHALL stop the cutover with the serving release untouched when the unit is not active after the switch. When the locked gateway release is the one running, the step SHALL restart nothing. When the locked gateway release is not built, or the release records none, the step SHALL leave a running gateway that speaks the release's wire version and stop the cutover otherwise, and SHALL say so when no gateway runs. The switch SHALL refuse a gateway that does not speak the wire of the serving release as well as of the release about to serve. When anything fails after the switch moves `current`, a failed probe included, it SHALL point `current` back at the previous gateway release, restart that one when it ran, and the cutover SHALL stop with the serving release untouched; the unit SHALL be disabled only when no previous gateway ran or it fails its probe too. A rollback SHALL run the gateway release the release it returns to locks.

#### Scenario: a release that speaks the running gateway's wire but locks another gateway {#deployment/FR-342/S1}
- **GIVEN** the gateway unit runs `0.9.0-000000000000`, speaking wire versions 2 and 1
- **AND** a release that speaks wire 2 and locks `1.2.3-abcdef123456`, which is built
- **WHEN** the before_cutover step runs
- **THEN** it names both gateway releases, switches `current` to `1.2.3-abcdef123456` and restarts the unit, and exits 0

#### Scenario: a release that locks the running gateway {#deployment/FR-342/S2}
- **GIVEN** a release that locks `0.9.0-000000000000`, the gateway release the unit runs
- **WHEN** the before_cutover step runs
- **THEN** it says nothing is restarted and calls no restart

#### Scenario: the build records the locked gateway {#deployment/FR-342/S3}
- **GIVEN** a build checkout that locks ex_sandbox `1.10.0` at `56441aff58cf`
- **WHEN** the after_build step runs
- **THEN** the release's `GATEWAY_ID` reads `1.10.0-56441aff58cf`
- **AND** a release without ex_sandbox records none

#### Scenario: a locked gateway that is not built {#deployment/FR-342/S4}
- **GIVEN** a release that locks a gateway release the gateway root does not hold, and speaks a wire version the running gateway speaks
- **WHEN** the before_cutover step runs
- **THEN** it names the missing gateway release, restarts nothing and exits 0

#### Scenario: a rollback runs its own gateway {#deployment/FR-342/S5}
- **GIVEN** the gateway unit runs `1.2.3-abcdef123456`
- **AND** the release a rollback returns to locks `0.9.0-000000000000`, which is built
- **WHEN** the before_cutover step runs
- **THEN** it switches `current` to `0.9.0-000000000000`, restarts the unit and exits 0

#### Scenario: a failed switch leaves the serving release untouched {#deployment/FR-342/S6}
- **GIVEN** a release that locks another gateway release than the one the unit runs
- **WHEN** the unit's restart fails after `current` has moved
- **THEN** `current` names the previous gateway release again and the unit is restarted on it
- **AND** the step exits nonzero saying the cutover stops and the serving release is untouched

#### Scenario: a new gateway that fails its probe is not kept {#deployment/FR-342/S7}
- **GIVEN** the gateway unit runs `0.9.0-000000000000`
- **AND** the locked gateway release `1.2.3-abcdef123456` fails its probe after the switch
- **WHEN** the before_cutover step runs
- **THEN** `current` names `0.9.0-000000000000` again, the unit is restarted on it and probed, and the step exits nonzero saying `switch refused: new gateway failed its probe; previous gateway restored`
- **AND** when `0.9.0-000000000000` fails its probe too, the unit is stopped and disabled and the deploy records `degraded`

### Requirement: `deployment/FR-343` - the status names the gateway release that runs

When the hosting manifest names the gateway root, `lagrange-status`'s `gateway` item for an active unit SHALL name the gateway release `current` points at, and SHALL fail naming it, the release the serving release locks, and `mix host.gateway` when the two differ. A serving release that records no locked gateway, or an empty gateway root, SHALL leave the item `ok`. While a deploy holds the deploy lock, a difference SHALL warn, saying a deploy is in progress, instead of failing.

#### Scenario: the serving release locks another gateway {#deployment/FR-343/S1}
- **GIVEN** an active gateway unit whose `current` names `1.12.2-732afe772cea`
- **WHEN** the serving release locks `1.12.3-0d155f54cae9`, then `1.12.2-732afe772cea`
- **THEN** the item fails naming both and `mix host.gateway`, then is ok naming `runs 1.12.2-732afe772cea`

#### Scenario: a deploy is switching the gateway {#deployment/FR-343/S2}
- **GIVEN** an active gateway unit whose `current` names another release than the serving release locks
- **WHEN** a deploy holds the deploy lock
- **THEN** the item warns naming both and `deploy in progress`, and the reader exits 0

### Requirement: `deployment/FR-344` - lost sandboxes come back in batches

Boot recovery SHALL mark every sandbox whose compute it finds lost `starting` before it queues any start, and SHALL queue the owed starts in batches of a configured size, 3 by default, queuing each batch after every sandbox of the previous one has left `starting` or a configured timeout, 120 s by default, has passed. A start that fails to queue SHALL go out again with the next batch; one still not queued at the end, or when waiting on a batch fails, SHALL be marked `failed` for the host-failure relaunch and named in the log, so no row stays `starting` without a queued start. One pass SHALL run at a time: a gateway `hello` during a pass SHALL run one more pass after it.

#### Scenario: a batch waits for the one before it {#deployment/FR-344/S1}
- **GIVEN** three lost sandboxes and a batch size of 2
- **WHEN** boot recovery runs
- **THEN** all three read `starting` and two starts are queued
- **AND** the third is queued only after the first two have left `starting`
- **AND** a batch that never leaves `starting` holds the next one only until the timeout

#### Scenario: a start that cannot be queued {#deployment/FR-344/S2}
- **GIVEN** lost sandboxes whose first start fails to queue
- **WHEN** boot recovery runs
- **THEN** the failed start is queued with the next batch
- **AND** when no start can be queued, every row reads `failed` with `mechanism_error` and the log names each one

### Requirement: `deployment/FR-358` - a row's browser tier is prepared for each loop account

A `lagrange_loop_repos` row MAY carry `assets`, a relative directory of the clone holding the product's `package-lock.json`. For such a row the `loop_host` role SHALL, as each loop account, in the loop checkout at converge and in every prepush seat clone at the start of each prepush run after `mix deps.get` (the run's `git clean` keeps that directory's `node_modules`), run `npm ci` in that directory when its lock file changed since the last good run, and SHALL run `npx playwright install chromium chromium-headless-shell` from it, so the browsers are the ones the installed Playwright pins, when that version changed or a pinned browser's directory in the account's cache holds no `INSTALLATION_COMPLETE` marker. An install that leaves a pinned directory incomplete SHALL be named as a failed step and SHALL leave no stamp. Both steps SHALL run without root and SHALL leave a stamp only on success; a failed step SHALL be named with the end of its output and SHALL NOT stop the converge. When the installed browser's shared libraries do not resolve, the role SHALL name the missing libraries and install no package. A row without `assets` SHALL get neither step. The loop rows check SHALL refuse, naming the row, an `assets` that is not a relative path without `..`. A second converge SHALL report no change.

#### Scenario: a row with assets gets the install and the browser as the account {#deployment/FR-358/S1}
- **GIVEN** a row with `assets: assets` and a clone whose `assets/package-lock.json` has no stamp
- **WHEN** the loop play converges
- **THEN** `npm ci` runs in the clone's `assets` and then `npx playwright install chromium chromium-headless-shell`, both through `lagrange-as` as the account, and the stamps hold the lock file's hash and the Playwright version

#### Scenario: a second converge changes nothing {#deployment/FR-358/S2}
- **GIVEN** the converged account with unchanged lock file and Playwright version
- **WHEN** the loop play converges again
- **THEN** neither command runs and the play reports no change for them

#### Scenario: a failed step is named and leaves no stamp {#deployment/FR-358/S3}
- **GIVEN** an `npm ci` that exits non-zero
- **WHEN** the loop play converges
- **THEN** the play passes with a warning that ends with the command's output, writes no stamp, and runs the step again on the next converge

#### Scenario: a row without assets is untouched, a bad value is refused {#deployment/FR-358/S4}
- **GIVEN** a row with no `assets`, and another whose `assets` is `../x`
- **WHEN** the loop rows check and the play run
- **THEN** the first row gets neither command, and the check refuses the second naming it

#### Scenario: an unresolved library is named and nothing is installed {#deployment/FR-358/S5}
- **GIVEN** a browser binary whose `ldd` output lists a library as not found
- **WHEN** the loop play converges
- **THEN** the play names that library in a warning and runs no apt step

### Requirement: `deployment/FR-604` - every mirror refuses Cyrillic in the messages of a pushed commit unless the pushed tip's product allows it

The `loop_host` role SHALL install a `pre-receive` hook on every repository mirror it declares, whatever the row's settings. The hook SHALL refuse a push whose new commits, those of `rev-list NEW --not --all`, hold Cyrillic in a message, naming the sha and the message line, and SHALL let a push of English messages, a branch with no new commit and a deletion through. Commits the mirror already holds SHALL NOT be judged. A `rev-list` that fails SHALL refuse the push.

The hook SHALL skip the check for an updated ref when the `.gatehouse.exs` at that ref's new tip holds exactly one `text: [...]` list whose first `cyrillic:` setting is `:allow` (`verification/FR-1041`), read with comments removed. The tip alone decides: the commit that adds the setting is not judged by it being absent before, and a push whose tip sets `:forbid` or drops the setting is judged whole. Each ref of a push SHALL be decided by its own tip. A file the match does not read as above, or no file, SHALL keep the check on.

#### Scenario: English on Cyrillic history {#deployment/FR-604/S1}
- **GIVEN** a mirror holding a commit with Cyrillic in its message
- **WHEN** a push adds an English commit
- **THEN** it is accepted

#### Scenario: a Russian quote in a person trailer {#deployment/FR-604/S2}
- **GIVEN** a pushed commit whose line 3 holds Cyrillic
- **WHEN** the mirror receives it
- **THEN** the push is refused naming the sha and line 3, the text is not repeated and the ref does not move

#### Scenario: a merge commit and a fixup {#deployment/FR-604/S3}
- **GIVEN** a push of a merge commit and a `fixup!` commit holding Cyrillic
- **WHEN** the mirror receives it
- **THEN** both are named and no ref of the push moves

#### Scenario: no new commit and a deletion {#deployment/FR-604/S4}
- **GIVEN** a new branch at an existing commit and then its deletion
- **WHEN** each is pushed
- **THEN** both are accepted

#### Scenario: every row gets the hook {#deployment/FR-604/S5}
- **GIVEN** the role's `mirrors.yml`
- **WHEN** its pre-receive task is read
- **THEN** it loops over every `lagrange_loop_repos` row with no `when:`

#### Scenario: the pattern is generated {#deployment/FR-604/S6}
- **GIVEN** the hook script
- **WHEN** its generated block is compared to `Gatehouse.Text.cyrillic_byte_pattern/0`
- **THEN** they are equal

#### Scenario: a tip that allows Cyrillic passes {#deployment/FR-604/S7}
- **GIVEN** a push whose tip `.gatehouse.exs` holds `text: [cyrillic: :allow]`, the first pushed commit adding it, and Cyrillic in the messages of both commits
- **WHEN** the mirror receives it
- **THEN** it is accepted

#### Scenario: a doubtful or opposite setting keeps the check {#deployment/FR-604/S8}
- **GIVEN** a tip with no setting, `:forbid`, `:forbid` before `:allow`, a commented `:allow`, `:allow` in another key, `:allowed`, or two `text:` lists
- **WHEN** a push with a Cyrillic message arrives
- **THEN** it is refused naming the sha

#### Scenario: the tip decides when a push turns the choice off {#deployment/FR-604/S9}
- **GIVEN** a push whose first commit adds `:allow` with Cyrillic in its message and whose tip commit sets `:forbid`
- **WHEN** the mirror receives it
- **THEN** it is refused naming the first commit

#### Scenario: each ref has its own tip {#deployment/FR-604/S10}
- **GIVEN** one push of a branch whose tip allows Cyrillic and a branch whose tip does not, each with a Cyrillic message
- **WHEN** the mirror receives it
- **THEN** the second is named with its ref and the first is not

#### Scenario: a new branch and a deletion on an allowing tip {#deployment/FR-604/S11}
- **GIVEN** a mirror whose main allows Cyrillic
- **WHEN** a new branch at that commit is pushed and then deleted
- **THEN** both are accepted

### Requirement: `deployment/FR-12262` - a run that waits for a seat keeps its place between its polls

Of two runs of one class that wait for a check seat, the one that asked first SHALL get the first seat that fits it, attached or detached. An attached run that `lagrange-mix` sends and the lane gate refuses SHALL hold one place in the queue detached runs wait in, by class, then arrival, and SHALL be told that place. The place SHALL stand while the run asks again, SHALL be given up when the run takes a seat, runs elsewhere or ends, and SHALL hold nobody back once the run has not asked for 90 seconds. A lane gate that knows no such place SHALL still take the run.

#### Scenario: the run that asked first runs first {#deployment/FR-12262/S1}
- **GIVEN** a host whose one seat is held and an attached run that waits for it
- **WHEN** five detached runs of the same class come after it and the seat is freed
- **THEN** the attached run takes the seat first, the five run after it, and the queue is empty at the end

#### Scenario: a run that is gone holds nobody back {#deployment/FR-12262/S2}
- **GIVEN** an attached run that waits for a held seat
- **WHEN** it is stopped, and when another one is killed outright and a detached run comes after it
- **THEN** the stopped run's place is gone at once, and the detached run takes the freed seat once the killed one has lapsed

#### Scenario: a lane gate from before the places takes the run {#deployment/FR-12262/S3}
- **GIVEN** a check host whose lane gate answers the new argument with its usage
- **WHEN** `lagrange-mix` sends it a run
- **THEN** the run takes the free seat

### Requirement: `deployment/FR-9341` - a partition of a table the migration creates is additive

The migration classifier of `deployment/FR-072` SHALL read a single literal `execute` string, bare or wrapped in one `DO $$ BEGIN ... END $$` block, as additive when it holds at least one partition statement and every statement in it is one of: `CREATE TABLE [IF NOT EXISTS] p PARTITION OF t` with a `DEFAULT` or `FOR VALUES` bound, where `t` is a created table; `ALTER TABLE [ONLY] t ATTACH PARTITION p` with such a bound, where `t` and `p` are both created tables; a row level security statement that `deployment/FR-383` admits, on a created table; or `DROP POLICY IF EXISTS x ON p`, where an earlier statement of the same string made `p` a partition. A created table is one a plain `create table` with no `prefix` made earlier in the same forward body, or a partition an earlier admitted statement made. The one-statement rule of `deployment/FR-383` SHALL hold for every other string. A partition statement on any other table, a string holding any other statement, control flow or a second dollar quote, and a string with no partition statement SHALL stay unclassifiable.

#### Scenario: a partition of a table created in the same migration is additive {#deployment/FR-9341/S1}
- **GIVEN** a migration whose `up/0` or `change/0` creates `moves` and then runs `CREATE TABLE ... PARTITION OF moves` with a `DEFAULT`, `FOR VALUES FROM ... TO`, `FOR VALUES IN` or `FOR VALUES WITH` bound, bare or in a `DO $$` block with `DROP POLICY IF EXISTS`, `ENABLE`, `FORCE` and `CREATE POLICY` on the new partition
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: a generated partitioned ledger migration is additive throughout {#deployment/FR-9341/S2}
- **GIVEN** the `up/0` a ledger generator writes: `create table` with `PARTITION BY RANGE`, its indexes, one `DO $$` block creating a default and yearly partitions each with its row policy, and row level security on the parent
- **WHEN** it is classified
- **THEN** no operation is withheld

#### Scenario: a partition made earlier counts as created {#deployment/FR-9341/S3}
- **GIVEN** a migration that creates `moves` and a partition of it, then enables row level security on the partition in a later `execute`, or that creates `moves` and `moves_old` and attaches `moves_old` to `moves`
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: a partition of an existing table is not additive {#deployment/FR-9341/S4}
- **GIVEN** the same partition statements on a table the migration did not create, ahead of its create, or after a `create_if_not_exists`, or an `ATTACH PARTITION` of a table the migration did not create or onto one it did not create
- **WHEN** it is classified
- **THEN** each of those statements is unclassifiable

#### Scenario: anything else in the string is not additive {#deployment/FR-9341/S5}
- **GIVEN** a string, bare or in a `DO $$` block, that creates a partition of a created table and also drops a table, drops a policy on a table it did not make a partition or without `IF EXISTS`, disables security, detaches a partition, secures a table the migration did not create, holds control flow or a second dollar quote, or a string of row level security statements with no partition
- **WHEN** it is classified
- **THEN** that statement is unclassifiable

### Requirement: `deployment/FR-2230` - a converge does not promise more image space than the disk can back

The storage role SHALL, before it makes or grows a loop image, refuse the converge when the sum, over the images, of each image's ceiling less its present size exceeds the free space of the filesystem that holds them less `lagrange_image_floor_gb` (default 10). The refusal SHALL name the added ceiling, the free space and the floor, and SHALL change nothing. An image whose ceiling is not above its present size SHALL add nothing.

#### Scenario: the ceilings it adds exceed the free space {#deployment/FR-2230/S1}
- **GIVEN** images of 20, 20 and 20 GB, none of which exists, and 40 GB free with a floor of 10
- **WHEN** the check runs
- **THEN** it fails naming 60, 40 and 10, and no image exists afterwards

#### Scenario: images that already exist add nothing {#deployment/FR-2230/S2}
- **GIVEN** the same images, all of which exist at their ceilings, and 13 GB free
- **WHEN** the check runs
- **THEN** it passes

### Requirement: `deployment/FR-2231` - what a CI build writes lives on a volume of fixed size

The `ci` role SHALL mount a loop image of `lagrange_ci_volume_gb` (default 10) gigabytes at each path of `lagrange_ci_volumes`, by default the build checkout (`lagrange_build_dir`) and the build account's runner `builds` directory, owned by the build account, and SHALL run the ceiling check of `deployment/FR-2230` over them first. A directory that holds files and is not yet a mount point SHALL have its entries moved onto the volume, none left hidden under the mount.

#### Scenario: the volumes {#deployment/FR-2231/S1}
- **WHEN** the role's defaults are rendered
- **THEN** `lagrange_ci_volumes` holds the build checkout and the build account's `builds` directory, each of the ceiling's size, owned by the build account

#### Scenario: existing files move onto the volume {#deployment/FR-2231/S2}
- **GIVEN** a directory that is not a mount point and holds two entries
- **WHEN** it is parked, mounted and filled
- **THEN** both entries are in the directory and the parking directory is gone, and a second run changes nothing

#### Scenario: a full volume stops the move {#deployment/FR-2231/S3}
- **GIVEN** a parked directory whose second entry cannot be moved
- **WHEN** it is filled
- **THEN** the run fails naming that entry, the first entry is on the volume and the second stays parked

### Requirement: `deployment/FR-2232` - each converge prunes releases and the build checkout

The `ci` role SHALL run `release.sh prune` over the product's root on every converge, and `git gc --prune=now` in the build checkout when it is a git repository, so staged and deployed releases beyond `current`, `previous`, `previous-2` and the slots' releases do not accumulate.

#### Scenario: the converge prunes {#deployment/FR-2232/S1}
- **WHEN** the prune task runs
- **THEN** `release.sh prune` runs with the product's root and release name, and `git gc --prune=now` runs in the build checkout; with no `.git` in the checkout the gc is skipped

### Requirement: `deployment/FR-431` - the loop host checks dependency drift on main each night

The loop_host play SHALL install for the prepush account a `systemd --user`
`lagrange-deps-drift.timer`, enabled, on `lagrange_loop_deps_drift_schedule`
(default `*-*-* 02:00:00`, `Persistent=true`), whose oneshot service runs
`mix lagrange.loop deps_drift` (`coding-loop/FR-804`) once per repository
marked prepush, in a seat's clone at the mirror's `main` tip. A second
converge SHALL change nothing.

#### Scenario: the converge installs the timer {#deployment/FR-431/S1}
- **GIVEN** a loop host with one repository marked prepush
- **WHEN** the loop_host play converges
- **THEN** the account holds `lagrange-deps-drift.timer` and its service, the timer is enabled on the default schedule, and a second converge changes nothing

#### Scenario: the service checks each prepush repository {#deployment/FR-431/S2}
- **GIVEN** two repositories marked prepush
- **WHEN** the service runs
- **THEN** it runs `mix lagrange.loop deps_drift` once in a seat's clone of each, at its mirror's `main` tip

### Requirement: `deployment/FR-550` — a drift summary describes one settled tree

The drift run SHALL record the build tree's commit and its `deps/lagrange` commit before and after the check, and SHALL write a summary only of a run during which neither moved and `deps/lagrange` stood at the revision `mix.lock` pins, running the check at most twice. The path unit SHALL also start the check when `deps/lagrange/.git/HEAD` changes.

#### Scenario: the framework moves during the check {#deployment/FR-550/S1}
- **GIVEN** a build tree whose `deps/lagrange` commit changes while the check runs
- **WHEN** the run ends
- **THEN** it checks again and the summary holds the findings of the second run only

#### Scenario: a framework behind its pin {#deployment/FR-550/S2}
- **GIVEN** a build tree whose `deps/lagrange` is not at the revision `mix.lock` pins
- **WHEN** the status reads the summary
- **THEN** it prints a `warn drift` line, a pending check, and does not fail on drift

### Requirement: `deployment/FR-474` - a converge names and records its Lagrange revision
`mix host.converge` SHALL read the commit of the Lagrange checkout that
holds the `lagrange_host` it runs, and the commit of the `lagrange` entry
of the repository's `mix.lock`. It SHALL print one `lagrange` row: `ok`
when the two are equal, `warn` naming both when they differ, and `warn`
naming the README's `lagrange_source/1` pin when the lock has no entry. It
SHALL NOT stop on either warning. With a known commit it SHALL pass the
commit and its ref to the play as `lagrange_source`, and the `loop_host`
role SHALL write them, with the converge's tags, to
`lagrange_loop_source_file` (`/etc/lagrange/lagrange-source`) under any
tag selection.

#### Scenario: a repository with no pin warns and converges {#deployment/FR-474/S1}
- **GIVEN** a loop host repository whose `mix.lock` has no `lagrange` entry
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** a `warn lagrange` row names the checkout's commit and the `lagrange_source` pin, the play's arguments hold `lagrange_source` with that commit, and the converge exits 0

#### Scenario: a checkout at the pin {#deployment/FR-474/S2}
- **GIVEN** a repository whose `mix.lock` pins the checkout's own commit
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** the row is `ok lagrange` with that commit

#### Scenario: the record survives a tag-scoped converge {#deployment/FR-474/S3}
- **GIVEN** `lagrange_source` with commit C and ref `fix`
- **WHEN** the `loop_host` role's source task runs under `--tags access`
- **THEN** `lagrange_loop_source_file` holds `commit C`, `ref fix` and `tags access`

### Requirement: `deployment/FR-475` - a converge of one host from a chosen Lagrange ref
`mix host.converge --host NAME --lagrange REF` SHALL resolve `REF` to a
commit in the Lagrange checkout, fetching it from `origin` when absent,
SHALL make or reuse a clone at that commit under
`_build/lagrange/<commit>` of the repository, and SHALL run
`mix host.converge` with the other arguments in the repository with
`LAGRANGE_PATH` naming the clone and `LAGRANGE_SOURCE_REF` naming `REF`,
exiting with its status. Without `--host` it SHALL refuse before any git
or play command.

#### Scenario: a branch the checkout holds {#deployment/FR-475/S1}
- **GIVEN** a Lagrange checkout with branch `fix` at commit B ahead of its `HEAD`
- **WHEN** `mix host.converge --host dev --lagrange fix --check` runs
- **THEN** the converge runs again as `mix host.converge --host dev --check` with `LAGRANGE_PATH` naming a clone whose `HEAD` is B and `LAGRANGE_SOURCE_REF` `fix`

#### Scenario: no host named {#deployment/FR-475/S2}
- **WHEN** `mix host.converge --lagrange fix` runs
- **THEN** it fails naming `--host`, and no command runs

### Requirement: `deployment/FR-476` - the loop probe names where a host's files come from
`mix host.probe --loop` SHALL read the host's `lagrange_loop_source_file`
as the loop owner and print one `lagrange` row: `ok` when its commit is the
one this repository converges from (`deployment/FR-474`), `warn` naming
the host's commit, ref and tags, this repository's commit and ref, and
`mix host.converge --check` when they differ, and `warn` when the host has
no record.

#### Scenario: a host converged from a branch {#deployment/FR-476/S1}
- **GIVEN** a host whose record names commit B, ref `fix` and tags `all`, and a repository converging from commit A
- **WHEN** `mix host.probe --loop` runs
- **THEN** a `warn` row names B, `fix`, A and `mix host.converge --check`

#### Scenario: a host converged from this repository's revision {#deployment/FR-476/S2}
- **GIVEN** a host whose record names the commit this repository converges from
- **WHEN** `mix host.probe --loop` runs
- **THEN** the `lagrange` row is `ok`

### Requirement: `deployment/FR-477` - a converge of one role by its tag
`mix host.converge --tags TAGS` SHALL hand `--tags TAGS` to
`ansible-playbook` together with the extra variables the converge adds
itself, and its `--dry-run` SHALL name the roles of the play that the tags
select. The generated loop play run with `--tags access` SHALL run the
`access` role's tasks, its `sshd` tasks among them, and of every other role
only the tasks tagged `always`.

#### Scenario: a tag-scoped converge keeps the hardening flag {#deployment/FR-477/S1}
- **GIVEN** a loop host inventory whose `ansible_user` is `admin`
- **WHEN** `mix host.converge --dry-run --tags access` plans the play
- **THEN** its arguments hold `--tags access` and `-e lagrange_admin_verified=true`, and a plan note names the role `access`

#### Scenario: the loop play under the access tag {#deployment/FR-477/S2}
- **GIVEN** the loop play `mix lagrange.host.playbook` writes for a loop host
- **WHEN** `ansible-playbook --list-tasks --tags access` lists it
- **THEN** the listing holds the `access` role's sshd drop-in and its `sshd -T` read-back and no task of `base`, `toolchain`, `databases`, `confinement` or `loop_host` but the `always` ones

### Requirement: `deployment/FR-2640` - the mix shim's run here stays in its caller's unit

`lagrange-mix` (`deployment/FR-1676`, `coding-loop/FR-1919`) SHALL start a
run on this host, its fallback run and its warm run alike, as a process of
its caller's own cgroup, at `nice -n 19` and with the caller's
`ERL_AFLAGS`. It SHALL NOT move that run into a new `systemd-run` scope or
slice. Stopping the caller's systemd unit therefore stops the run with it
(`coding-loop/FR-475`).

#### Scenario: a fallback run stays in the caller's cgroup {#deployment/FR-2640/S1}
- **GIVEN** a stand-in `systemd-run` that records each call, and every check host refusing as busy while this host has room
- **WHEN** `lagrange-mix test` runs
- **THEN** the stand-in `systemd-run` was never called, the run ran under `nice -n 19`, and the stand-in mix saw `LAGRANGE_MIX_RUN=fallback:PID`

#### Scenario: a warm run stays in the caller's cgroup {#deployment/FR-2640/S2}
- **GIVEN** the same stand-in and a light gate that the primary refuses as busy
- **WHEN** `lagrange-mix format --check-formatted` runs
- **THEN** the stand-in `systemd-run` was never called and the warm run ran under `nice -n 19`

### Requirement: `deployment/FR-2042` - a fleet declares its git primary, and every chain starts there

A fleet file MAY name `primary:`, the inventory name of a loop row; without it the first loop row SHALL be the git primary. A `primary` that names no row, or a check row, SHALL be refused on read, naming it. Each product's forward chain SHALL start at the primary when it holds the product, followed by the product's other hosts in row order. `LagrangeHost.Fleet.derive/2` SHALL give each host `name`; `primary`, true when it heads the chain of every product it holds; and `targets`, for each product whose chain it does not head, the url of the head's mirror (`primary`) and the names of the hosts that forward that product to it (`from`): its predecessor in the chain and each loop host that routes heavy runs to it and holds the product.

#### Scenario: without `primary` the first loop row heads each chain {#deployment/FR-2042/S1}
- **GIVEN** rows `dev` (loop: lagrange, resher), `check` (check: lagrange, resher) and `loop2` (loop: lagrange, shop) and no `primary`
- **WHEN** each host's values are derived
- **THEN** `dev` is the primary with no targets, `check` is a target of `dev`'s lagrange from `dev` and `loop2` and of `dev`'s resher from `dev`, and `loop2` is a target of `dev`'s lagrange from `check`

#### Scenario: a declared primary heads each chain it holds {#deployment/FR-2042/S2}
- **GIVEN** the rows of S1 and `primary: "loop2"`
- **WHEN** each host's values are derived
- **THEN** `loop2` is the primary and forwards lagrange to `dev`, `dev` forwards lagrange and resher to `check`, `dev` is a target of `loop2`'s lagrange from `loop2` alone and authorizes `loop2`'s key with the `git-shell` command

#### Scenario: a primary that is a check row or no row is refused {#deployment/FR-2042/S3}
- **GIVEN** a fleet whose `primary` names the check row `check`, then one naming `gone`
- **WHEN** it is read
- **THEN** each is refused naming the value

### Requirement: `deployment/FR-2043` - a forward target's mirror takes pushes only from its forwarders

For each `lagrange_loop_repos` row named in `lagrange_fleet.targets`, the loop_host role SHALL write `lagrange-forward-target` in the row's mirror: a line `primary=URL` and one line `from=NAME` per forwarder. Every other mirror SHALL hold no such file. Every mirror SHALL set `receive.advertisePushOptions`, and a row the fleet derives SHALL carry `forward_from`, this host's name, which the post-receive forward sends as the push option `lagrange-forward=NAME` on each of its pushes. The pre-receive hook of a mirror holding the file SHALL, once armed (`deployment/FR-2047`), refuse a push whose `lagrange-forward` option is missing or names a host the file does not list, before any ref moves, with a message naming the primary's url; a mirror without it SHALL take the push as before. A seeded row whose mirror is a target SHALL not be seeded from the workstation.

#### Scenario: a target admits its forwarders alone {#deployment/FR-2043/S1}
- **GIVEN** a mirror whose target file names the primary and `from=dev`, `from=loop2`, armed by `dev`
- **WHEN** a push arrives with no option, with `lagrange-forward=intruder`, with another option, and with `lagrange-forward=loop2`
- **THEN** the first three are refused naming the primary's url and move no ref, and the last moves main

#### Scenario: a mirror off a target takes every push {#deployment/FR-2043/S2}
- **GIVEN** a mirror without the target file
- **WHEN** a push arrives with and without the option
- **THEN** both move main

#### Scenario: the role writes and removes the target file {#deployment/FR-2043/S3}
- **GIVEN** rows `lagrange` and `shop` and fleet values naming `lagrange` a target of `dev` and `loop2`
- **WHEN** the mirror tasks converge, then converge again without a fleet
- **THEN** the first writes lagrange's file with the primary and both names, none for shop, and push options on both mirrors; the second removes lagrange's file and its `lagrange-forward-armed`

#### Scenario: a fleet forward reaches a guarded target, a client's push does not {#deployment/FR-2043/S4}
- **GIVEN** a converged target mirror admitting `dev`, and a converged source mirror whose row forwards to it with `forward_from: dev`
- **WHEN** a client pushes main to the source, then pushes a new main to the target directly
- **THEN** the target's main is the source's after the first push, whose option arms the target, and the second push is refused naming the primary and leaves it there

### Requirement: `deployment/FR-2044` - `mix host.fleet primary` switches the primary without losing a ref

`mix host.fleet primary NAME [--fleet FILE]` SHALL refuse a NAME the fleet lacks and a NAME that is the primary already, before anything runs. For each product the old primary and NAME share, it SHALL push every head and tag of the old primary's mirror to NAME's, from the old primary as its forward (`lagrange-forward=OLD`) and with no forced refspec; a refusal SHALL stop the switch, naming the refused refs, with the fleet file unchanged and no host converged. Then it SHALL write `primary: NAME`, make a check row NAME a loop row and give the old primary NAME's former role, and converge the old primary first, NAME next, then each host sharing a product with either, by their `dir`, naming a host without one as skipped.

#### Scenario: the refs move, then the fleet flips, then the old primary converges first {#deployment/FR-2044/S1}
- **GIVEN** a fleet `dev` (loop: lagrange, shop), `check` (check: lagrange), `loop2` (loop: lagrange), `other` (loop: axonn)
- **WHEN** `mix host.fleet primary check` runs with scripted transfer and converge
- **THEN** lagrange moves from `dev` to `check`, then `dev`, `check` and `loop2` converge in that order, `other` is not converged, and the fleet names `check` primary, `check` a loop row and `dev` a check row

#### Scenario: a ref that cannot fast-forward stops the switch {#deployment/FR-2044/S2}
- **GIVEN** the fleet of S1 and a transfer refused with a non-fast-forward of `refs/heads/main`
- **WHEN** `mix host.fleet primary check` runs
- **THEN** it fails naming `refs/heads/main`, converges nothing and leaves the fleet file byte for byte

#### Scenario: the primary already, or an unknown host, is refused {#deployment/FR-2044/S3}
- **GIVEN** the fleet of S1
- **WHEN** `mix host.fleet primary dev` and `mix host.fleet primary gone` run
- **THEN** each is refused before any transfer or converge

### Requirement: `deployment/FR-2045` - the fleet alone decides where clients push

With a fleet, a `lagrange_loop_repos` row whose own `forward` names a fleet host's address SHALL stop `mix host.converge` before Ansible runs, naming the row and the fleet: only the fleet forwards between its hosts. The train queue SHALL run only on the fleet's primary (`lagrange_trainq_enabled` false where `lagrange_fleet.primary` is false); on a host that names `lagrange_trainq_account` but is not the primary, the role SHALL stop and disable the train's timer and service and remove their units, keeping the queue's state. Loops, lanes and the train push to their host's own mirror, so a switch of the primary needs no change on any client.

#### Scenario: a row's own forward to a fleet host stops the converge {#deployment/FR-2045/S1}
- **GIVEN** a host repository naming a fleet whose check host is `gate@192.0.2.30`, and a row `resher` with its own `forward: "gate@192.0.2.30:/srv/git/resher.git"`
- **WHEN** `mix host.converge` runs, then runs with that forward pointing outside the fleet
- **THEN** the first stops naming `resher` and the fleet, and the second's derived lagrange row carries `forward_from: dev`

#### Scenario: off the primary the train's units are removed {#deployment/FR-2045/S2}
- **GIVEN** a unit directory holding the train's service and timer and a queue state file
- **WHEN** the role's train-off tasks converge
- **THEN** both units are gone and the state file is unchanged

### Requirement: `deployment/FR-2047` - a target never refuses its forwarder because of converge order

A forward target's guard SHALL arm when a push carries a `lagrange-forward` option naming a host its target file lists: the pre-receive hook SHALL then add that name to `lagrange-forward-armed` in the mirror. While no name of `lagrange-forward-armed` is listed in the target file, the hook SHALL admit a push without such an option and print a warning naming the primary's url; once one is, it SHALL refuse it as `deployment/FR-2043` says. The role SHALL remove `lagrange-forward-armed` wherever it removes the target file. A fleet forward to a mirror that does not advertise push options SHALL be sent again without the option, so a forwarder converged before its target still lands. The fleet's hosts MAY be converged in any order.

#### Scenario: the guard arms on its forwarder's first option {#deployment/FR-2047/S1}
- **GIVEN** a target mirror listing `from=dev`, first unarmed, then armed by `dev`, then armed only by `gone`, a name it no longer lists
- **WHEN** an older forwarder pushes twice without the option to the unarmed one; a newer one pushes with `lagrange-forward=dev`, then a push comes without it; pushes with `lagrange-forward=intruder`, with another option and with none reach the one armed by `dev`; and a push without the option reaches the one armed by `gone`
- **THEN** both older pushes land with a warning and arm nothing; the newer push lands and arms `dev`, and the push after it is refused naming the primary; all three on the armed mirror are refused; and the last lands with a warning

#### Scenario: a forwarder converged first reaches a target without push options {#deployment/FR-2047/S2}
- **GIVEN** a bare mirror that does not advertise push options, and a converged source mirror whose row forwards to it with `forward_from: dev`
- **WHEN** a client pushes main and a lane branch to the source
- **THEN** both reach the target

### Requirement: `deployment/FR-446` - a lane-gate run ends when its last client hangs up

`lagrange-lane-gate REPO [GATE] < BUNDLE` (`deployment/FR-370`,
`deployment/FR-422`) SHALL record, as it takes a seat, the process of the
SSH session that started it (its nearest ancestor named `sshd` or
`sshd-session`, else its parent). It SHALL count its client as gone once
that process has exited or the entry no longer descends from it, or once a
write of the run's output to its standard output fails. The unit's output
SHALL go to the seat's run log, never to the client's descriptor, and the
entry SHALL copy the log to its standard output, so a dead or blocked client
neither holds nor stops the unit's writes.

Once no client of the run is attached (`deployment/FR-447`) for
`LANE_GATE_ORPHAN_S` seconds (300 when unset, 0 at once), checked every
`LANE_GATE_POLL_S` seconds (5 when unset), the entry SHALL stop the seat's
unit, restore the clone as on any end, release the seat, append
`lane-gate: seat N of REPO stopped, its client is gone` to the run log and
exit 129. The run log of a seat's last run SHALL stay in the logs directory
after the seat is released.

A claim SHALL free a seat whose holder is alive but has had no client for
longer than `LANE_GATE_ORPHAN_S` by its lock's record, and a seat whose
holder recorded no session process and has parent pid 1. It SHALL free a
live holder's seat by ending the holder with SIGTERM, so the holder's own
end stops the unit, restores the clone and removes the lock, and only when
the lock is still there after `LANE_GATE_GRACE_S` (`deployment/FR-448`)
stop the unit and remove the lock itself.

#### Scenario: the client goes mid-run {#deployment/FR-446/S1}
- **GIVEN** `LANE_GATE_ORPHAN_S=0`, `LANE_GATE_POLL_S=1` and a precommit on seat 1 whose gate prints a line and then runs for 60 s
- **WHEN** the process that started the entry is killed after the first line
- **THEN** within 3 s the seat's unit is stopped, the entry exits 129, the seat's lock is gone, the clone is at the bundle's base, the seat's last run log ends with the hangup line, and the next bundle takes seat 1

#### Scenario: a rerun inside the orphan time keeps the run {#deployment/FR-446/S2}
- **GIVEN** `LANE_GATE_ORPHAN_S=10` and a run of tree T whose client was killed
- **WHEN** a bundle of T for the same gate arrives 2 s later
- **THEN** the unit is not stopped, the new client attaches to the run and exits with its status, and with no new client after 10 s a run is stopped as in S1

#### Scenario: a held seat with no client is freed {#deployment/FR-446/S3}
- **GIVEN** seat 1's lock naming a live process that traps SIGTERM and recorded as without a client since longer than `LANE_GATE_ORPHAN_S`, and seat 2 held by a live holder with a live session process
- **WHEN** a bundle of another tree arrives
- **THEN** seat 1's holder receives SIGTERM, the tree runs on seat 1 once its lock is gone, and seat 2's holder receives no signal

### Requirement: `deployment/FR-447` - a claim of a tree already running joins its run

A bundle whose tree (`HEAD^{tree}` of its commit) and gate equal those of a
run that holds a seat of the same repository SHALL attach to that run
instead of taking a seat, refusing with 75 or starting a unit, whether or
not a seat is free. The attached entry SHALL print
`lane-gate: seat N of REPO runs tree TREE in lagrange-runs.slice as UNIT, attached`,
copy the run's log from its start to its standard output, and exit with
the run's exit, 129 or 124 included. Each attached entry SHALL count as a
client of the run for `deployment/FR-446`, and ends alone, leaving the run,
when its own client goes. A bundle of the same tree for another gate SHALL
be claimed as any other bundle.

#### Scenario: the same tree with every seat held {#deployment/FR-447/S1}
- **GIVEN** seat 1 running a precommit of tree T and seat 2 held by tree U
- **WHEN** a bundle of T arrives for `precommit`
- **THEN** it prints the attached seat line for seat 1, prints the run's output from its first line, exits with the run's status, and no second unit and no third lock exist

#### Scenario: the first client goes, the attached one stays {#deployment/FR-447/S2}
- **GIVEN** `LANE_GATE_ORPHAN_S=0`, a run of tree T on seat 1 and a second client attached to it
- **WHEN** the first client is killed and the run then ends with status 3
- **THEN** the unit is not stopped, and the attached entry exits 3

#### Scenario: another gate does not attach {#deployment/FR-447/S3}
- **GIVEN** seat 1 running a precommit of tree T and seat 2 free
- **WHEN** a bundle of T arrives for `prepush`
- **THEN** it takes seat 2 and starts its own unit

### Requirement: `deployment/FR-448` - a lane-gate run has a wall time

The `loop_host` role SHALL write `LANE_GATE_MAX_S_PRECOMMIT` and
`LANE_GATE_MAX_S_HEAVY` into `lane-gate-REPO.env` from
`lagrange_loop_lane_gate_max_seconds` (`precommit:` and `heavy:`), and the
entry SHALL read the second for `prepush` and `step:NAME`. A run still
going at its wall time SHALL be stopped, the clone restored and the seat
released, and the entry SHALL append and print
`lane-gate: seat N of REPO ran over its wall time of S s; stopped` and
exit 124. The unit SHALL carry `RuntimeMaxSec` of the wall time plus
`LANE_GATE_GRACE_S` (300 when unset), and a claim SHALL free a seat, as
`deployment/FR-446` frees a live holder's, whose run started longer ago
than the wall time plus that grace. A wall time of 0 SHALL turn the limit
off.

#### Scenario: a run over its wall time is stopped {#deployment/FR-448/S1}
- **GIVEN** `LANE_GATE_MAX_S_PRECOMMIT=2` and a precommit whose gate runs for 60 s
- **WHEN** the entry runs it
- **THEN** within 4 s it prints the wall-time line, exits 124, the unit was started with `RuntimeMaxSec=302`, the lock is gone and the clone is at the base

#### Scenario: the role writes the wall times once {#deployment/FR-448/S2}
- **GIVEN** a loop host row with lane-gate seats and `lagrange_loop_lane_gate_max_seconds` unset
- **WHEN** the role converges twice
- **THEN** `lane-gate-REPO.env` holds both wall times from the role's defaults and the orphan time, and the second converge reports no change

#### Scenario: a seat held past its wall time is freed {#deployment/FR-448/S3}
- **GIVEN** seat 1's lock naming a live holder with a live session process and a start older than its wall time plus the grace, and seat 2 held
- **WHEN** a bundle of another tree arrives
- **THEN** seat 1's holder receives SIGTERM and the tree runs on seat 1 once its lock is gone

### Requirement: `deployment/FR-286` — a role variable has one default

No variable SHALL be defaulted in the `defaults/main.yml` of two package roles. The names more than one role reads SHALL be defaulted in the `host_context` role only.

#### Scenario: a name defaulted twice {#deployment/FR-286/S1}
- **GIVEN** the package roles of every package keeping roles
- **WHEN** their defaults are read
- **THEN** no variable name appears in two of them

### Requirement: `deployment/FR-287` — a role reading a host fact depends on the host context

A package role that reads a variable `host_context` defaults SHALL list `host_context` among its `meta/main.yml` dependencies, so the role converged alone sees the generated site's values.

#### Scenario: a role reading a host fact {#deployment/FR-287/S1}
- **GIVEN** a package role whose tasks or templates read `lagrange_product`
- **WHEN** its `meta/main.yml` is read
- **THEN** its dependencies name `host_context`

### Requirement: `deployment/FR-9356` - the rehearsal seat's account lives on its own quota-bound filesystem

With `lagrange_loop_rehearsal: present`, the `loop_host` role SHALL make a sparse XFS image of `lagrange_loop_rehearsal_size_gb` gigabytes at `lagrange_loop_rehearsal_image`, an fstab line mounting it at `lagrange_loop_rehearsal_mount` with `loop,nodev,nosuid,prjquota`, the mount, the account `lagrange_loop_rehearsal_user` with its home at `MOUNT/home`, project `lagrange_loop_rehearsal_project_id` on that home with a hard block limit of `lagrange_loop_rehearsal_quota_gb` gigabytes, the account's `~/.config/systemd/user` and `~/loops`, and lingering for the account. Each step SHALL act only when the host differs from it, so a converge right after a converge changes nothing. In check mode the role SHALL name each change and make none.

#### Scenario: the account's home is on its own image with a project quota {#deployment/FR-9356/S1}
- **GIVEN** a host with no rehearsal seat
- **WHEN** the role converges with `lagrange_loop_rehearsal: present`
- **THEN** the image is formatted XFS, the fstab line carries `prjquota`, the mount is up, the account's home is under the mount, the home carries the project and its hard limit, and the account lingers

#### Scenario: a second converge changes nothing {#deployment/FR-9356/S2}
- **GIVEN** a host the role converged with `lagrange_loop_rehearsal: present`
- **WHEN** the role converges again with the same vars
- **THEN** the play reports `changed=0` and no tool that changes the host runs

### Requirement: `deployment/FR-9357` - the rehearsal seat's slice is capped below the loop's runs

The role SHALL write a drop-in `10-lagrange-rehearsal.conf` for the seat account's system `user-UID.slice` under `lagrange_loop_slice_units` holding `CPUQuota=lagrange_loop_rehearsal_cpu_quota` and `MemoryMax=lagrange_loop_rehearsal_memory_max`, and reload the system manager when it changes. Before any change, the converge SHALL refuse a `lagrange_loop_rehearsal_memory_max` that is not a share of memory below `lagrange_loop_runs_memory_max`.

#### Scenario: the slice carries the caps {#deployment/FR-9357/S1}
- **GIVEN** a host with no rehearsal seat
- **WHEN** the role converges with `lagrange_loop_rehearsal: present`
- **THEN** the seat account's slice drop-in holds `CPUQuota=1600%` and `MemoryMax=15%` and the system manager is reloaded

#### Scenario: a cap at or above the runs slice is refused {#deployment/FR-9357/S2}
- **GIVEN** `lagrange_loop_runs_memory_max` of `45%`
- **WHEN** the role converges with `lagrange_loop_rehearsal_memory_max: 45%`
- **THEN** the converge fails naming `lagrange_loop_runs_memory_max` and no tool that changes the host runs

### Requirement: `deployment/FR-9358` - the rehearsal seat has its own database role and mirrors

The role SHALL make a Postgres login role named for the seat account with `CONNECTION LIMIT lagrange_loop_rehearsal_connection_limit` (default 40), correcting the limit of an existing role, and database `lagrange_loop_rehearsal_database` owned by it, correcting its owner. It SHALL make a bare repository `NAME.git` under `lagrange_loop_rehearsal_mirrors_dir` for each name in `lagrange_loop_rehearsal_mirrors`, and the directory and every file under it SHALL be owned by the seat account and writable by no one else.

#### Scenario: the role, the database and the mirrors {#deployment/FR-9358/S1}
- **GIVEN** a host with no rehearsal seat
- **WHEN** the role converges with `lagrange_loop_rehearsal: present`
- **THEN** the Postgres role has connection limit 40 and owns `lagrange_loop_rh`, and `lagrange.git` and `rhprod.git` are bare repositories with no group or other write bit

### Requirement: `deployment/FR-9359` - state absent removes the rehearsal seat

With `lagrange_loop_rehearsal: absent`, the role SHALL remove the seat's mirrors and their directory once empty, drop its database and Postgres role, turn its lingering off, stop its slice, remove the account and its slice drop-in, unmount and remove the mount point, remove the fstab line and delete the image, each only when present, so a second removal changes nothing.

#### Scenario: teardown leaves nothing {#deployment/FR-9359/S1}
- **GIVEN** a host the role converged with `lagrange_loop_rehearsal: present`
- **WHEN** the role converges with `lagrange_loop_rehearsal: absent`, and then again
- **THEN** no account, mount, fstab line, image, slice drop-in, lingering, Postgres role, database or mirror of the seat remains, and the second converge reports `changed=0`

### Requirement: `deployment/FR-12244` - a proof the host lost starts a new proof, never a repair

When the proof `lagrange-green` waits on ends with exit 75, 130, 137 or 143, refused for room, cancelled or killed, `lagrange-green` SHALL write neither `lagrange-green-failed` nor a record of the tip and SHALL leave `green`. After 75 or 137 it SHALL prove the newest tip again at once, three lost proofs at most, and SHALL then exit 75; after 130 or 143 it SHALL exit 75. This holds over the last sentence of `deployment/FR-2217`; every exit neither names SHALL mark main red as that sentence says.

#### Scenario: a killed proof is made again and marks nothing red {#deployment/FR-12244/S1}
- **GIVEN** a main tip whose proof is killed, then refused for room, then passes
- **WHEN** `lagrange-green` runs once
- **THEN** it starts three proofs of the tip and records `passed`; when every proof is killed it stops after three, exits 75 and leaves no `lagrange-green-failed`

### Requirement: `deployment/FR-357` - a loop host keeps its scratch space under a ceiling

The `loop_host` role SHALL remove the loop's and the gates' temporary
directories older than 1 day, SHALL run each loop account's `gc` and its
worktree age rule (`coding-loop/FR-353`) and prune its container build
cache and unused images older than 2 days once a day, and SHALL cap the
system journal at `loop_host_journal_max` (default 500M). The daily
timer SHALL run once per loop account through `lagrange-as`, so each
account sweeps the temporary directories, worktrees and container cache
it owns. The run SHALL write to the journal each path it could not
remove with its owner, and the role SHALL make the files it installs
under the loop's checkouts (such as the Ansible collections) owned by the
loop account that uses them, not by root. A second converge SHALL change
nothing.

The role SHALL also age the top-level entries of `/tmp` of any owner on a
loop host: an entry none of whose files was accessed or modified in the
last `loop_host_tmp_age` (default 3 days) is removed. The rule SHALL keep
`systemd-private-*`, `tmux-*`, `ssh-*`, `snap-private-tmp` and the
`.X11-unix`, `.ICE-unix`, `.font-unix`, `.XIM-unix` and `.Test-unix`
entries.

#### Scenario: the rules on a converged host {#deployment/FR-357/S1}
- **GIVEN** the role's Molecule scenario
- **WHEN** it converges
- **THEN** the tmpfiles rules, the daily timer per loop account and the journald limit are in place

#### Scenario: an old temporary directory {#deployment/FR-357/S2}
- **GIVEN** the converged scenario with a `/tmp/gl-old` directory 2 days old and a `/tmp/gl-new` directory 1 hour old
- **WHEN** the tmpfiles clean runs
- **THEN** `/tmp/gl-old` is gone and `/tmp/gl-new` stays

#### Scenario: two accounts' temporary directories {#deployment/FR-357/S4}
- **GIVEN** two loop accounts that each own a `/tmp/gl-*` directory older than 1 day
- **WHEN** the daily timer runs
- **THEN** both are gone

#### Scenario: any owner's old entry under an ad-hoc name {#deployment/FR-357/S5}
- **GIVEN** the converged scenario with an `/tmp/dev2-build-x` directory 4 days old, an `/tmp/dev2-build-y` directory 1 hour old and an `/tmp/systemd-private-x` directory 4 days old
- **WHEN** the tmpfiles clean runs
- **THEN** `/tmp/dev2-build-x` is gone and the other two stay

#### Scenario: idempotent {#deployment/FR-357/S3}
- **GIVEN** the converged scenario
- **WHEN** it converges again
- **THEN** no task reports a change

### Requirement: `deployment/FR-1939` - the lane-gate claim lock is race-free and never ends red

A claim of the lane-gate claim lock (`deployment/FR-447`) SHALL remove a stale lock only under a removal lock held by
one waiter at a time, and only when, read again under it, the lock still names the dead pid the waiter judged, or still
names no pid and is older than a minute. A claimer whose pid write fails, or whose lock then names another pid, SHALL
claim again. A release SHALL remove the lock only when it names the releaser. A claim that cannot take the lock within
its bound SHALL end with exit 75; a failure inside the claim SHALL NOT end the entry with exit 1.

#### Scenario: a lock removed before its pid was written is claimed again {#deployment/FR-1939/S1}
- **GIVEN** a free seat and a claim lock that another process removes right after this entry created it
- **WHEN** a bundle arrives for `precommit`
- **THEN** the entry takes the claim lock again, runs the gate, exits 0 and prints no `No such file or directory`

#### Scenario: a stale removal spares a lock taken after the dead pid was read {#deployment/FR-1939/S2}
- **GIVEN** a claim lock naming a dead pid, replaced by a lock of a live process L after the entry read the dead pid
- **WHEN** a bundle arrives for `precommit`
- **THEN** while L lives the lock still names L and the gate has not run; once L is gone the entry takes the lock, runs
  the gate and exits 0

#### Scenario: a dead claimer's lock is taken over {#deployment/FR-1939/S3}
- **GIVEN** a claim lock naming a dead pid
- **WHEN** a bundle arrives for `precommit`
- **THEN** the entry takes the claim lock, runs the gate and exits 0

### Requirement: `deployment/FR-487` - the loop host cuts a stable tag when green and the canary agree on one commit

The loop_host play SHALL install `/usr/local/bin/lagrange-stable-tag` beside `lagrange-green`. `lagrange-stable-tag MIRROR SHA` SHALL create the annotated tag `stable-YYYY-MM-DD` (the UTC date) on SHA in MIRROR when `refs/heads/green` of MIRROR is SHA and the last `canary` verdict row of the repository for SHA in the verdict stream has status `ok`; the annotation SHALL name the green proof and that row's id. It SHALL create no tag when green is elsewhere, when that row is absent or not `ok`, when a tag of that name already exists, or when a `stable-*` tag already names SHA, and in every case SHALL exit 0. `lagrange-green` SHALL run it after it moves green, and `lagrange-canary` after it writes an `ok` row, so whichever of the two finishes second cuts the tag.

#### Scenario: green and an ok canary row on one commit cut the tag {#deployment/FR-487/S1}
- **GIVEN** a mirror whose `green` is SHA and a stream holding an `ok` canary row for SHA
- **WHEN** `lagrange-stable-tag` runs for SHA
- **THEN** the mirror holds the annotated tag `stable-<today>` on SHA, naming green and the row's id

#### Scenario: no agreement cuts nothing {#deployment/FR-487/S2}
- **GIVEN** `green` names another commit, or the last canary row for SHA is `warned`, or there is no canary row for SHA
- **WHEN** `lagrange-stable-tag` runs for SHA
- **THEN** no tag is created and it exits 0

#### Scenario: at most one tag a day and one per commit {#deployment/FR-487/S3}
- **GIVEN** `stable-<today>` already exists on another commit, or a `stable-*` tag already names SHA
- **WHEN** `lagrange-stable-tag` runs for SHA with green and an ok row
- **THEN** no tag is created or moved

#### Scenario: the canary finishing second cuts the tag {#deployment/FR-487/S4}
- **GIVEN** a mirror whose `green` is already SHA
- **WHEN** `lagrange-canary` builds SHA with every product passing
- **THEN** the mirror holds `stable-<today>` on SHA

### Requirement: `deployment/FR-546` - the lane gate and the prepush prepare every asset directory of the clone

`lagrange-lane-gate REPO` and `lagrange-prepush --refresh` SHALL treat as asset directories the directory of every git-tracked `package-lock.json` of the checked-out tree and the row's `assets` when set. Their clean SHALL keep each directory's `node_modules`. After `mix deps.get` they SHALL run `npm ci` in each directory whose lock hash moved since the seat's last good run or whose `node_modules` is gone, and SHALL install the browser once per seat. A row without `assets` SHALL need no setting for a product that tracks its locks.

#### Scenario: two directories survive the clean and are installed {#deployment/FR-546/S1}
- **GIVEN** a row without `assets` and a tree tracking `apps/one/assets/package-lock.json` and `apps/two/assets/package-lock.json`
- **WHEN** a lane runs `lagrange-lane-gate REPO precommit`
- **THEN** both directories are prepared after `mix deps.get`, and the gate sees both `node_modules`

#### Scenario: a second run installs nothing {#deployment/FR-546/S2}
- **GIVEN** a seat whose two `node_modules` the previous run installed
- **WHEN** the next run on the same locks starts
- **THEN** the clean keeps both and no `npm ci` runs

#### Scenario: the browser is installed once {#deployment/FR-546/S3}
- **GIVEN** two tracked locks, one naming `playwright-core`
- **WHEN** a run prepares the directories
- **THEN** the browser step runs once, in the directory that names it, and the other directory takes `--npm-only`

#### Scenario: the prepush refresh keeps every directory {#deployment/FR-546/S4}
- **GIVEN** a clone with two tracked locks and an installed `node_modules` in each
- **WHEN** `lagrange-prepush --refresh` cleans and prepares the clone
- **THEN** both `node_modules` survive the clean

### Requirement: `deployment/FR-432` - the loop host keeps a warm Hex cache and resolves offline from it

The `loop_host` role SHALL keep one Hex cache per host in
`lagrange_hex_cache_dir`, set as `HEX_HOME` for every loop account, filled
by a timer on `lagrange_hex_cache_schedule` (default every 6 hours) and
after each landing that changes a tracked lock, with the registry and
every package the tracked locks of the served repositories name. A
`mix deps.get` the host runs SHALL be retried once with `HEX_OFFLINE=1`
when it fails on the network within 30 seconds, recording
`deps_offline_fallback`; a package missing from the cache SHALL still
fail, naming it.

#### Scenario: hex.pm does not answer {#deployment/FR-432/S1}
- **GIVEN** a converged host whose cache holds every package of a repository's lock, and the Hex API address unreachable
- **WHEN** a lane gate runs `mix deps.get` for that repository
- **THEN** the fetch succeeds from the cache and one `deps_offline_fallback` event is recorded

#### Scenario: the role installs the cache {#deployment/FR-432/S2}
- **GIVEN** a loop host inventory with two served repositories
- **WHEN** the role is converged in check mode
- **THEN** it renders the cache directory, the timer on the default schedule, the service that fetches both repositories' locks, and `HEX_HOME` in each loop account's environment

### Requirement: `deployment/FR-1498` - the loop host refreshes dependency locks weekly and lands them on green

The loop_host role SHALL install `lagrange-deps-refresh` and a weekly user
timer per repository marked prepush. Each run SHALL clone the mirror's main,
run each tracked lock's writer within the ranges its manifest allows, and
commit the locks it moved as one commit. With no lock moved it SHALL write
`unchanged` and run no prepush. Otherwise it SHALL prove the commit with the
prepush helper; on green it SHALL move the mirror's main to it when main has
not moved since the clone, else push it as `deps/refresh-YYYY-MM-DD`; on red
it SHALL push that branch and name the red. Each run SHALL write its outcome
to `MIRROR/lagrange-deps-refresh` and one verdict row when the writer is
installed.

#### Scenario: a green refresh moves main {#deployment/FR-1498/S1}
- **GIVEN** a mirror whose main pins a dependency below the newest version its range allows, and a prepush helper stub that passes
- **WHEN** `lagrange-deps-refresh` runs
- **THEN** the mirror's main is one commit ahead holding the moved lock, and the outcome file names it as landed

#### Scenario: a red or overtaken refresh lands as a branch {#deployment/FR-1498/S2}
- **GIVEN** the same mirror and a prepush helper stub that fails, or one that passes while main moves meanwhile
- **WHEN** `lagrange-deps-refresh` runs
- **THEN** main is left where it is, `deps/refresh-YYYY-MM-DD` holds the refresh commit, and the outcome file names the red or the moved main

#### Scenario: nothing to update {#deployment/FR-1498/S3}
- **GIVEN** a mirror whose locks are current
- **WHEN** `lagrange-deps-refresh` runs
- **THEN** no prepush is run and the outcome file says `unchanged`

### Requirement: `deployment/FR-9355` - a mirror refuses settings on main its loop checkout cannot read

The `loop_host` role SHALL write `lagrange-settings-check` in the mirror of each row with a loop checkout, naming the
checkout's compiled libraries (`lib=`) and the ref it judges (`ref=refs/heads/main`), and SHALL remove it from every
other mirror. The mirror's pre-receive hook SHALL load a pushed `.gatehouse.exs` of that ref whose blob changed with
`Gatehouse.Config.check/1` from those libraries and SHALL refuse the push with the commit, the ref and the refusal.
A push of another ref, of an unchanged `.gatehouse.exs`, or one whose check cannot run SHALL be admitted, the last
with a warning.

#### Scenario: unreadable settings on main are refused {#deployment/FR-9355/S1}
- **GIVEN** a mirror with the hook and a check file naming libraries that hold gatehouse
- **WHEN** a push of `main` sets `.gatehouse.exs` to `[no_such_setting: true]`
- **THEN** it is refused naming the commit, `refs/heads/main` and `no_such_setting`, and `main` does not move

#### Scenario: other refs, unchanged settings and an unrunnable check pass {#deployment/FR-9355/S2}
- **GIVEN** the mirror of S1
- **WHEN** a push of `main` leaves `.gatehouse.exs` alone, a lane branch carries the refused file, and then `main`
  carries it while the check file names libraries that do not exist
- **THEN** each push is admitted, the last with "lagrange-settings: warning: admitted unchecked"

### Requirement: `deployment/FR-2639` - every VM the roles start, and every login shell, runs with busy-wait off

`lagrange-as` SHALL start every command with `ERL_AFLAGS` holding
`+sbwt none +sbwtdcpu none +sbwtdio none`, after the `ERL_AFLAGS` it keeps
(the caller's with `-e` or as the same account, else none), and SHALL add
nothing when that value already holds `+sbwt`. The loop_host role SHALL
install `/etc/profile.d/lagrange-busy-wait.sh`, which adds the same flags to
a login shell's `ERL_AFLAGS` once and leaves a value holding `+sbwt` as it is.

#### Scenario: lagrange-as turns busy-wait off and keeps an operator's value {#deployment/FR-2639/S1}
- **GIVEN** a caller with no `ERL_AFLAGS`, then `+S 4:4`, then `+sbwt short`
- **WHEN** `lagrange-as` runs a command as the same account, with no flag, `-n` and `-e`
- **THEN** the command sees the flags, then `+S 4:4` and the flags, then `+sbwt short`

#### Scenario: a login shell turns busy-wait off once {#deployment/FR-2639/S2}
- **GIVEN** the profile file the role installs in `/etc/profile.d`
- **WHEN** a shell sources it once and twice with no `ERL_AFLAGS`, once with `+S 8:8` and once with `+sbwt short`
- **THEN** it holds the flags once, `+S 8:8` and the flags, and `+sbwt short`

### Requirement: `deployment/FR-1940` - every tenant's routes come from its row

A tenant's allocated row SHALL carry `routes`, a list of `{name, hosts, port_offset}`: the list
its declared row sets, else `web` on its domains at offset 0 and `admin` on `admin.` and its
first domain at offset 5. A declared route SHALL hold a unique lowercase name, one host name or
more and an offset inside the slot, and any other value SHALL be refused before any change,
naming the row. The host's converge SHALL render each route to both slots' `port_base +
port_offset` from one platform template: in a site of its own in the tenant's site file, or,
for routes other than `web`, inside the site of the catch-all part the row names. No edge part
SHALL write a console route of its own. The slot's environment SHALL carry each route's
`<NAME>_PORT` and `LAGRANGE_<NAME>_HOST` from the same list.

#### Scenario: a row's console is routed by default {#deployment/FR-1940/S1}
- **GIVEN** `shop` declares `shop.example` and `www.shop.example` at index 1 and no `routes`
- **WHEN** the host converges
- **THEN** `shop.caddy` holds a site `admin.shop.example` routing to `127.0.0.1:4205` and `127.0.0.1:4305` with the serving path, and Caddy validates it before it lands

#### Scenario: a row renames a host or leaves admin out {#deployment/FR-1940/S2}
- **WHEN** `shop` sets `routes` to `web` and `admin` on `console.shop.example`, or to `web` alone
- **THEN** the console site is `console.shop.example`, or `shop.caddy` holds the `web` site alone

#### Scenario: routes outside their shape are refused {#deployment/FR-1940/S3}
- **WHEN** `shop` sets a route host to `admin.shop.example { respond 200 }`, an offset of 6, or one name twice
- **THEN** `mix lagrange.host.playbook` writes nothing and names `shop`

#### Scenario: a catch-all row's routes come from the same template {#deployment/FR-1940/S4}
- **WHEN** `demo`'s row names `lagrange_hosting`
- **THEN** `demo-lagrange_hosting.caddy` holds the platform's route for `admin.demo.example` once, and none when `demo`'s routes leave `admin` out

#### Scenario: the release reads the routed host and port {#deployment/FR-1940/S5}
- **WHEN** `shop` converges as the host's tenant or from the host repo
- **THEN** its slot environment holds `ADMIN_PORT=4205` and `LAGRANGE_ADMIN_HOST` from `shop`'s `admin` route, none when the route is left out, and `admin.` and the PHX_HOST for a product with no row

### Requirement: `deployment/FR-2304` - a tenant product runs an instance on its host's row

A tenant product, one whose inventory names its host with `lagrange_host` or `lagrange_host_owner`, MAY list instance names in `lagrange_instances`. `mix host.converge`, `mix host.deploy`, `mix host.rollback` and `mix host.status` SHALL take `--instance NAME` for such a product when NAME is in that list and is not the product's release, and SHALL then act on NAME alone, with every account, path, unit, env file and database named for NAME and the product's release built and run. The converge SHALL name NAME as the only product of the run and SHALL take NAME's slots, ports and domains from NAME's row in the host's ledger, never from the tenant's inventory. A converge whose host ledger holds no row for NAME, or a row whose `release` is not the product's release, SHALL stop before any change on the host, naming the host repo's row to set. An `--instance` that names no entry of `lagrange_instances`, or names the release, SHALL be refused before anything runs on a host, naming the product's instances. Without `--instance` each command SHALL behave exactly as it does without `lagrange_instances`.

#### Scenario: a tenant's instance acts on the instance alone {#deployment/FR-2304/S1}
- **GIVEN** a tenant product with release `shop` whose inventory names its host and sets `lagrange_instances: [shopstage]`
- **WHEN** `mix host.converge --instance shopstage --dry-run` and `mix host.deploy --instance shopstage --dry-run` run
- **THEN** the converge passes `lagrange_product=shopstage`, `lagrange_release_name=shop`, `lagrange_instance_release=shop` and `shopstage` as the only product, passes no domain of its own, and its notes say the instance serves on its row in the host's ledger, and the deploy's commands name `shopstage` and no path or account of `shop`

#### Scenario: the tenant's production without the switch is unchanged {#deployment/FR-2304/S2}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.converge --dry-run` and `mix host.deploy --dry-run` run without `--instance`
- **THEN** their commands and extra vars equal those of the same inventory without `lagrange_instances`

#### Scenario: a tenant's switch naming no instance is refused {#deployment/FR-2304/S3}
- **GIVEN** the inventory of S1
- **WHEN** `mix host.deploy --instance shopqa`, or `mix host.deploy --instance shop`, runs
- **THEN** it raises naming `shopstage` as the product's instance, and nothing is sent to the host

#### Scenario: the host's ledger holds the instance's row for its release {#deployment/FR-2304/S4}
- **GIVEN** a host ledger whose rows are `demo`, `shop` and `shopstage` (index 3, `release: shop`)
- **WHEN** the converge of S1 reads it on the host
- **THEN** it goes on, and a ledger with no `shopstage` row, or with a `shopstage` row of another release or of none, stops it naming `shopstage` and release `shop` before any change

### Requirement: `deployment/FR-2238` - an instance serves on its own row's ports

An instance SHALL take its slot table and its epmd port from its own allocated row, read from the host's ledger for a tenant's instance and from the host's allocation for a host repo's instance, and SHALL never fall back to the default table that the product's production uses. The release env's `PORT`, `ADMIN_PORT` and `LAGRANGE_PLATFORM_UPSTREAM` SHALL name the ports of the slot table the converge serves on.

#### Scenario: an instance serves on its own row's ports {#deployment/FR-2238/S1}
- **GIVEN** rows `demo` (index 0), `shop` (index 1) and `shopstage` (index 3, `release: shop`)
- **WHEN** the platform defaults resolve for `shopstage` as a tenant's instance from the ledger, and as a host repo's instance from the allocation
- **THEN** both give slots at 4600 and 4700 and epmd port 4375, and `demo` keeps 4000, 4100 and 4369

#### Scenario: the release env names the instance's ports {#deployment/FR-2238/S2}
- **GIVEN** a converge serving on a slot table at 4600 and 4700
- **WHEN** the release env renders
- **THEN** `PORT` is 4600, `ADMIN_PORT` is 4605 and `LAGRANGE_PLATFORM_UPSTREAM` is `127.0.0.1:4600 127.0.0.1:4700`

### Requirement: `deployment/FR-472` - a loop host converge hardens sshd
When the inventory's `ansible_user` of a `kind: :loop_host` host is set and
is not `root`, `mix host.converge` SHALL pass `lagrange_admin_verified=true`
to the play, so the `access` role hardens sshd. With `root`, or with none,
it SHALL NOT pass it.

#### Scenario: a converge as a non-root owner hardens {#deployment/FR-472/S1}
- **GIVEN** a loop host inventory whose `ansible_user` is `admin`
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** its arguments hold `-e lagrange_admin_verified=true`

#### Scenario: a converge as root does not {#deployment/FR-472/S2}
- **GIVEN** a loop host inventory whose `ansible_user` is `root`
- **WHEN** `mix host.converge --dry-run` plans the play
- **THEN** its arguments hold no `lagrange_admin_verified`

### Requirement: `deployment/FR-454` - a check host authorizes its gate clients
The `loop_host` role SHALL write each `lagrange_loop_gate_clients` row's
`key` into the owner's `~/.ssh/authorized_keys` inside one managed block,
each line prefixed `restrict`, and SHALL keep the lines outside the block.

#### Scenario: two clients, one later dropped {#deployment/FR-454/S1}
- **GIVEN** an owner whose authorized keys hold a person's key, and rows `dev1-130` and `mac`
- **WHEN** the role converges, then converges again with `mac` removed
- **THEN** the file holds the person's key and `restrict` with `dev1-130`'s key, and not `mac`'s

### Requirement: `deployment/FR-455` - a client host names its check hosts
For `lagrange_loop_check_hosts` rows of `host` and `repos`, the converge
SHALL generate `/etc/lagrange/check-host.key` (ed25519, `0640`, the loop
group) when absent, print its public half, forward each push to a named
repository's mirror to `<host>:/srv/git/<repo>.git` with that key beside the
row's own `forward`, and write `/etc/lagrange/heavy-seats.exs` naming each
host as a seat of each of its repositories, with the check host's mirror
as the seat's `remote`.

#### Scenario: one check host for two repositories {#deployment/FR-455/S1}
- **GIVEN** a row `host: gate@178.172.172.255, repos: [lagrange, resher]`
- **WHEN** the role converges twice
- **THEN** the key exists once, both mirrors' post-receive forwards to the check host, the seats file names the host for both repositories, and the second converge changes nothing

#### Scenario: a row's forward key is a path, not a credential {#deployment/FR-455/S2}
- **GIVEN** a `lagrange_loop_repos` row with `forward` and `forward_key: /etc/lagrange/check-host.key`
- **WHEN** the declaration is checked
- **THEN** it passes

### Requirement: `deployment/FR-456` - the toolchain probe runs from the root directory
The `toolchain` role's probe that runs each pinned executable as each
account SHALL run it from `/`, so an account that cannot read the ansible
user's home still boots the BEAM.

#### Scenario: the probe does not inherit the ansible user's home {#deployment/FR-456/S1}
- **GIVEN** the `toolchain` role's task that runs each pinned executable as each account
- **WHEN** its arguments are read
- **THEN** it runs with `chdir: /`

### Requirement: `deployment/FR-457` - a new lane-gate seat answers before its first run
The converge SHALL leave the first lane-gate clone of each repository
checked out at the mirror's branch with its dependencies fetched and
compiled, so `lagrange-lane-gate REPO heavy seat` answers on a host that
has not run a gate yet.

#### Scenario: a fresh check host reports its seat {#deployment/FR-457/S1}
- **GIVEN** a loop host converged once, with a lane-gate row and no gate run since
- **WHEN** `lagrange-lane-gate REPO heavy seat --json` runs
- **THEN** it exits 0 with the seat's report

#### Scenario: a seat answers after a run that moved the lock {#deployment/FR-457/S2}
- **GIVEN** a lane-gate run whose commit locks a dependency at another revision than its base, ended with the clone back at the base
- **WHEN** `lagrange-lane-gate REPO heavy seat --json` runs
- **THEN** it exits 0 with the seat's report rather than a lock mismatch

### Requirement: `deployment/FR-458` - a lane-gate run has its repository's environment
A run of `lagrange-lane-gate REPO` SHALL have the `env` of the repository's
row, as the loop checkout's runs have it, so a gate that picks its database
or toolchain from that environment runs the same on a check host as on the
loop host.

#### Scenario: the row's env reaches the gate unit {#deployment/FR-458/S1}
- **GIVEN** a loop host row whose repository has `env: %{"RESHER_TEST_PG" => "container"}` and a lane-gate seat
- **WHEN** the converge writes the lane-gate settings and a gate run starts
- **THEN** the settings carry `RESHER_TEST_PG=container` and the unit's environment has it

### Requirement: `deployment/FR-470` - a run under the pinned toolchain finds phx_new
The toolchain converge SHALL install the `phx_new` archive into the pinned
Elixir's `MIX_HOME`, which mise sets for every run under the toolchain,
whenever any account is to hold the archive, so a gate that generates a
Phoenix project finds it on a fresh host as on one an operator fixed by hand.

#### Scenario: a fresh host's toolchain holds phx_new {#deployment/FR-470/S1}
- **GIVEN** a toolchain converge with `lagrange_toolchain_phx_new_accounts` set and a pinned Elixir whose `MIX_HOME` holds only hex
- **WHEN** the converge runs
- **THEN** `MIX_HOME/archives` holds a `phx_new-*` archive, and a second converge installs nothing

### Requirement: `deployment/FR-471` - a seat's branches are the mirror's
Before a run, `lagrange-lane-gate` SHALL set each branch of the seat's clone
to the mirror's, so a prepush whose base is the mirror's `main` finds the
local `main` at the same commit and is not refused as judged against a
stale base.

#### Scenario: a seat runs after main moved {#deployment/FR-471/S1}
- **GIVEN** a seat clone made when the mirror's `main` was at A, and the mirror's `main` now at B
- **WHEN** a prepush run starts on that seat
- **THEN** the clone's `main` is at B before the gate runs, and the run is not refused for a stale base

### Requirement: `deployment/FR-473` - a new repository on a host starts on main
The toolchain converge SHALL set git's `init.defaultBranch` to `main` for
every account of the host, so a repository a gate or a test creates without
naming a branch starts on `main` as it does on a workstation.

#### Scenario: a test's repository on a fresh host {#deployment/FR-473/S1}
- **GIVEN** a fresh host whose git names no default branch
- **WHEN** the toolchain converge runs and an account runs `git init` in a new directory
- **THEN** the new repository's HEAD is `refs/heads/main`

### Requirement: `deployment/FR-2040` - the mix of a loop host asks the class its caller names

The mix of a loop host (`deployment/FR-1676`) SHALL send each run to `lagrange-lane-gate REPO mix:SPEC` with
`--class` set to `LAGRANGE_MIX_CLASS` when it is `main`, `land` or `lane`, and `lane` when it is unset. Another value
SHALL send the run as `lane` and say so once on stderr. `LAGRANGE_MIX_URGENT=1` with the class `land` SHALL add
`--urgent`; with another class it SHALL add nothing.

#### Scenario: a run goes as lane unless its caller names a class {#deployment/FR-2040/S1}
- **GIVEN** a loop host checkout with a check host set
- **WHEN** `mix test` runs with no `LAGRANGE_MIX_CLASS`, then with `LAGRANGE_MIX_CLASS=land LAGRANGE_MIX_URGENT=1`, then with `LAGRANGE_MIX_CLASS=main LAGRANGE_MIX_URGENT=1`
- **THEN** the lane gate is asked `--class=lane`, then `--class=land --urgent`, then `--class=main` with no `--urgent`

### Requirement: `deployment/FR-2041` - the mix of a loop host runs its installs here

The mix of a loop host SHALL run `mix local.hex`, `mix local.rebar`, `mix archive` and every `mix archive.*` task here,
with the real mix, at once, as it runs `mix help`: they install into the account that runs them and compile nothing,
so they never wait for a seat.

#### Scenario: an install never waits for a seat {#deployment/FR-2041/S1}
- **GIVEN** a loop host checkout with a check host set
- **WHEN** `mix local.hex --force`, `mix local.rebar --force` and `mix archive.install x` run
- **THEN** each runs with the real mix here and none reaches the check host

### Requirement: `deployment/FR-291` — the edge files are validated before they are written

The converge SHALL validate a new edge environment file against the Caddyfile in place, and a new Caddyfile against the environment in place, before either replaces the old file, and SHALL leave the old file when Caddy refuses the new one.

#### Scenario: both edge templates validate {#deployment/FR-291/S1}
- **GIVEN** the platform role's tasks
- **WHEN** the tasks writing the edge environment and the Caddyfile are read
- **THEN** each has a `validate:` that runs `caddy validate` with the candidate file

### Requirement: `deployment/FR-2021` - the forward log holds one line per forward and the refs it moved, and stays bounded

The `post-receive` hook the `loop_host` role writes for every mirror that forwards (`deployment/FR-303`, `deployment/FR-455`) SHALL write to `forward.log`, per forward, one line `TIME forward to URL pushed=N rejected=M exit=RC`, where N counts the refs the push created, updated, forced or deleted and M the refs it refused, followed by the `main held` line of `deployment/FR-443` when the hold applies, the porcelain line of each ref the push moved or refused, and the push's error output. A ref the target already holds (porcelain flag `=`) SHALL leave no line. Before it forwards, the hook SHALL check the size of `forward.log`: past 10 MB (10485760 bytes) it SHALL keep the newest 10 MB as `forward.log.1`, replacing any older copy, and start `forward.log` empty, so a mirror holds at most two log files of about 10 MB each. The hook SHALL still exit 0 whatever the forward or the rotation returns.

#### Scenario: an up-to-date ref leaves no line {#deployment/FR-2021/S1}
- **GIVEN** a converged mirror whose row forwards to a local bare repository, and `main` and `green` already forwarded
- **WHEN** a new branch is pushed to the mirror
- **THEN** the forward's record is its summary line with `pushed=1 rejected=0 exit=0` and the one line of the new branch, and no line names `main` or `green`

#### Scenario: a rejected ref leaves its line {#deployment/FR-2021/S2}
- **GIVEN** a converged mirror whose forward target refuses `refs/heads/main`
- **WHEN** `main` and a branch are pushed to the mirror
- **THEN** the summary line reads `pushed=1 rejected=1 exit=1`, the record holds the `!` line of `refs/heads/main` and the line of the branch, and the push to the mirror succeeds

#### Scenario: the log rotates past its bound {#deployment/FR-2021/S3}
- **GIVEN** a mirror whose `forward.log` is past 10 MB and an older `forward.log.1`
- **WHEN** `main` is pushed to the mirror
- **THEN** `forward.log.1` holds exactly the newest 10 MB of the old log, the older copy is gone, and `forward.log` holds only the new forward's record

### Requirement: `deployment/FR-2630` - the loops are first on a loop host's CPU

For every loop owner, the loop_host role SHALL write the `systemd --user` unit `loop.slice` with `CPUWeight` from
`lagrange_loop_watch_cpu_weight` (default 5000), above every other slice of the owner's user manager, with the memory
ceilings of `app.slice`, and for each loop unit the drop-in `10-loop-slice.conf` with `Slice=loop.slice`. A running loop
unit whose drop-in changed SHALL restart once onto it. The role SHALL write, under `lagrange_loop_slice_units` (default
`/etc/systemd/system`), the drop-in `user-<owner uid>.slice.d/10-lagrange-loop.conf` with `CPUWeight` from
`lagrange_loop_owner_cpu_weight` (default 1000), above the 100 of a pool lane account's slice, and SHALL run
`systemctl daemon-reload` when it changes. A second converge SHALL change nothing.

#### Scenario: the weights order loops, seats and pool lanes {#deployment/FR-2630/S1}
- **GIVEN** a converge of an owner's slices with the defaults
- **WHEN** the play runs twice
- **THEN** `loop.slice` weighs more than `prepush.slice`, `heavy.slice`, `app.slice`, `lagrange.slice` and the containers' `user.slice`, the owner's system slice drop-in weighs more than 100, the first run reloads the system manager and the second reports `changed=0`

#### Scenario: a loop unit runs in loop.slice {#deployment/FR-2630/S2}
- **GIVEN** a running loop unit
- **WHEN** a converge finds its drop-in in place, then one finds it edited by hand
- **THEN** the first restarts nothing; the second restores `Slice=loop.slice` and restarts the unit once

### Requirement: `deployment/FR-224` — a degraded deploy raises an operator alert

The host's alert check SHALL fire one operator alert while the last row of the product's `deploys.log` reads `degraded`, naming the row's sha and time and the unit whose journal holds the cause. A later row that does not read `degraded` SHALL resolve it. The alert SHALL fire whether the cutover's probe or the gateway step wrote the outcome.

#### Scenario: a gateway that failed its probe {#deployment/FR-224/S1}
- **GIVEN** a gateway step that stopped a gateway after a failed probe and wrote `degraded`, while the platform's own launch passes
- **WHEN** the next minute's check runs
- **THEN** a `deploy.degraded` alert fires naming the row's sha and `journalctl -u ex-sandbox-gateway.service`

#### Scenario: a cutover with no sandbox launch {#deployment/FR-224/S2}
- **GIVEN** a cutover whose probe failed in both slots and wrote `degraded`
- **WHEN** the next minute's check runs
- **THEN** a `deploy.degraded` alert fires naming the row's sha and the probe unit

#### Scenario: a good deploy after a degraded one {#deployment/FR-224/S3}
- **GIVEN** a firing `deploy.degraded` alert
- **WHEN** a later deploy appends a row reading `ok`
- **THEN** the next check resolves the alert

#### Scenario: no degraded row {#deployment/FR-224/S4}
- **WHEN** the last row of `deploys.log` reads `ok`, `failed` or `gateway`
- **THEN** no `deploy.degraded` alert fires

### Requirement: `deployment/FR-225` — a gateway switch moves the platform's running sandboxes to it

After a gateway switch whose probe passed, the step SHALL have the serving release move each running sandbox it launched without the gateway to the new gateway, without a platform deploy. The step SHALL report how many of how many moved. A sandbox that has not moved within the relaunch window SHALL leave the step's outcome `degraded` and SHALL be named. A switch whose probe failed SHALL move nothing.

#### Scenario: a switch from the platform's own launcher {#deployment/FR-225/S1}
- **GIVEN** a stopped gateway and three running sandboxes the platform launched itself
- **WHEN** the gateway step switches to a gateway that passes its probe
- **THEN** all three run through the gateway, the step reports `moved 3 of 3`, and no release slot restarted

#### Scenario: a sandbox that does not move {#deployment/FR-225/S2}
- **GIVEN** three platform-launched sandboxes, one of whose starts fails under the gateway
- **WHEN** the gateway step finishes its relaunch window
- **THEN** it reports `moved 2 of 3`, names the third, and the outcome is `degraded`

#### Scenario: a failed probe moves nothing {#deployment/FR-225/S3}
- **GIVEN** a gateway whose probe sandbox fails to start
- **WHEN** the gateway step runs
- **THEN** no sandbox is stopped or relaunched

### Requirement: `deployment/FR-294` - a prepush proof shares the CPU evenly with the loop's work, and both have a memory ceiling

For every loop owner, the loop_host play SHALL write the `systemd --user` unit `prepush.slice` with `CPUWeight=100` and `IOWeight=100`, and the drop-in `app.slice.d/10-lagrange.conf` with `CPUWeight=100` and `IOWeight=100`, so a prepush proof and the loop's units and attended `systemd-run --user` runs share a contested CPU evenly. The proof slice's name SHALL hold no `-`, so it sits beside `app.slice` and not under it. Both files SHALL carry `MemoryHigh` and `MemoryMax` from the role's defaults: the proof slice's fits the most test lanes the gate's budget runs on the host, and `app.slice`'s leaves room for the system and a proof when a process in it runs away. When either file changes, the play SHALL reload the owner's user manager. `lagrange-prepush` SHALL start its unit in `prepush.slice`. A second converge SHALL change nothing.

#### Scenario: the converge weighs the proof evenly with the loop's work {#deployment/FR-294/S1}
- **GIVEN** a repository row marked `prepush: true` that the owner works in
- **WHEN** the loop play converges, and then converges again
- **THEN** the owner's `prepush.slice` holds `CPUWeight=100` and `IOWeight=100`, `app.slice.d/10-lagrange.conf` holds `CPUWeight=100` and `IOWeight=100`, the proof slice's name holds no `-`, and the second converge reports no change

#### Scenario: a prepush unit starts in the proof slice {#deployment/FR-294/S2}
- **GIVEN** the converged account
- **WHEN** `lagrange-prepush` starts a proof of a branch
- **THEN** it calls `systemd-run --user` with the unit `lagrange-prepush-<short>` and `--slice=prepush.slice`

#### Scenario: both slices carry a memory ceiling {#deployment/FR-294/S3}
- **GIVEN** the role's memory defaults, and separately an owner with no repository marked `prepush: true`
- **WHEN** the loop play converges
- **THEN** `prepush.slice` holds the proof's `MemoryHigh` and `MemoryMax`, `app.slice.d/10-lagrange.conf` holds the loop's `MemoryHigh` and `MemoryMax`, and the owner without a prepush repository still gets the drop-in with the loop's ceiling

### Requirement: `deployment/FR-2306` - every VM of a loop account runs with busy-wait off

For every loop owner, the loop_host play SHALL write
`~/.config/environment.d/62-lagrange-busy-wait.conf` holding
`ERL_AFLAGS=+sbwt none +sbwtdcpu none +sbwtdio none`, and reload the owner's
user manager when it changes. A second converge SHALL change nothing.

#### Scenario: the converge turns busy-wait off for the user manager's units {#deployment/FR-2306/S1}
- **GIVEN** a repository row marked `prepush: true` that the owner works in
- **WHEN** the loop play converges, and then converges again
- **THEN** the owner's `62-lagrange-busy-wait.conf` holds that `ERL_AFLAGS` line and the second converge reports no change

### Requirement: `deployment/FR-360` - every repository marked prepush gets its own seats

The `loop_host` role SHALL give each repository row with `prepush: true`
its own prepush settings, clones and seats, however many such rows an
account holds, and `lagrange-prepush` SHALL take the repository as its first
argument. A seat SHALL be prepared at the start of each run with the row's
`assets:` steps, so a run never starts on a seat that lacks them.

#### Scenario: two products in one account {#deployment/FR-360/S1}
- **GIVEN** an account with rows `lagrange` and `resher`, both `prepush: true`
- **WHEN** the role renders the account
- **THEN** each repository has its own settings file and two seat clones, and `lagrange-prepush resher main SHA` uses RESHER's

#### Scenario: a seat without its browser {#deployment/FR-360/S2}
- **GIVEN** a RESHER seat whose browser cache is empty
- **WHEN** a RESHER prepush starts on it
- **THEN** the seat's `assets:` steps run before `mix prepush`, and the browser tier finds its browser

### Requirement: `deployment/FR-361` - a product's prepush runs in the queue and records its pass

`lagrange-prepush REPO BRANCH SHA` SHALL enqueue the run in the host's
heavy-run queue, run it in `prepush.slice`, run the product's prepush alias
through the gate wrapper so a green run records its pass for the commit, and
write the run's verdict row. A run refused for want of a seat SHALL be
queued, not refused.

#### Scenario: RESHER beside a rehearsal {#deployment/FR-361/S1}
- **GIVEN** a host whose seats are held by a Lagrange rehearsal
- **WHEN** `lagrange-prepush resher main SHA` runs
- **THEN** it prints a queue id, starts when a seat frees, runs in `prepush.slice`, and on green the pass for SHA is recorded and a green verdict row exists

#### Scenario: a product red {#deployment/FR-361/S2}
- **GIVEN** a RESHER prepush that fails in its browser tier
- **WHEN** it ends
- **THEN** no pass is recorded and a red verdict row names the failed step

### Requirement: `deployment/FR-478` - one fleet file derives every link between hosts

A fleet file SHALL be an Elixir map `%{hosts: [row]}`, each row holding `name` (the host's inventory name), `ssh` (`owner@address`, the account that owns the host's mirrors), `role` (`:loop` or `:check`), `products` (repository names), `dir` (its host repository, relative to the fleet file), and the public keys `host_key` and `fleet_key` when recorded. `LagrangeHost.Fleet.derive/2` SHALL give, for one host and from the rows alone:

- `forwards`: for each product, the hosts holding it in row order form a chain, and the host forwards the product's mirror to the next one, `<ssh>:/srv/git/<product>.git`;
- `authorized`: the `fleet_key` of each host that forwards to it, routes heavy runs to it, or holds a product whose chain it heads (its claims and ids, `deployment/FR-2303`), prefixed `restrict` on a check host and `restrict,command="git-shell -c \"$SSH_ORIGINAL_COMMAND\""` on a loop host;
- `peers`: the address and `host_key` of each host it forwards to or routes to, and the head of each product it holds when that head is another host;
- `seats`: for a loop host, the seats file text naming, per product it holds, each check host holding that product as a seat with the check host's mirror as its `remote`; none for a check host.

A row with a duplicate `name`, a `role` outside the two, or a missing `ssh` SHALL be refused, naming the row.

#### Scenario: a three-host chain {#deployment/FR-478/S1}
- **GIVEN** rows `dev` (loop: lagrange, resher), `check` (check: lagrange, resher) and `loop2` (loop: lagrange, axonn), each with a `fleet_key`
- **WHEN** each host's values are derived
- **THEN** `dev` forwards both products to `check`, `check` forwards lagrange to `loop2`, `loop2` forwards nothing; `check` authorizes `dev`'s key with `restrict`, `loop2` authorizes `check`'s key with the `git-shell` command, `dev` authorizes the keys of `check` and `loop2` with the `git-shell` command, and `dev` is a peer of `check` and `loop2`

#### Scenario: a loop host's seats are the check hosts of its products {#deployment/FR-478/S2}
- **GIVEN** the rows of S1
- **WHEN** the seats of `dev`, `loop2` and `check` are derived
- **THEN** `dev`'s seats file names `check` for lagrange and resher, `loop2`'s names `check` for lagrange only, and `check` has none

#### Scenario: a malformed row is refused {#deployment/FR-478/S3}
- **GIVEN** a fleet with two rows named `dev`
- **WHEN** it is read
- **THEN** it is refused naming `dev`

### Requirement: `deployment/FR-479` - a host repository that names a fleet converges with its derived values

A host repository's `ops/host.exs` MAY name `fleet:`, a fleet file relative to the repository. Then `mix host.converge` SHALL find the inventory's host in the fleet, write its derived values as a variables file passed with `-e @FILE`, and fill `forward` and `forward_key` (`/etc/lagrange/fleet.key`) of each `lagrange_loop_repos` row that sets no `forward`. A host the fleet does not name, or a repository that also sets `lagrange_loop_check_hosts`, SHALL stop the converge before Ansible runs, naming the fleet.

#### Scenario: the converge carries the derived forward {#deployment/FR-479/S1}
- **GIVEN** a loop host repository naming a fleet in which it forwards lagrange, with rows `lagrange` (no `forward`) and `resher` (its own `forward`)
- **WHEN** `mix host.converge` plans the play
- **THEN** its arguments hold `-e @FILE`, and the file's `lagrange_loop_repos` gives lagrange the derived forward and fleet key and leaves resher's own forward

#### Scenario: a hand check-host row beside a fleet is refused {#deployment/FR-479/S2}
- **GIVEN** a host repository naming a fleet and setting `lagrange_loop_check_hosts`
- **WHEN** `mix host.converge` runs
- **THEN** it stops before Ansible, naming the fleet

### Requirement: `deployment/FR-480` - the loop host role installs the fleet's links

When `lagrange_fleet` is set, the `loop_host` role SHALL keep `/etc/lagrange/fleet.key` (ed25519, made once, the mirror owner's, the loop group's, `0640`) and its public half; write the derived `authorized` lines into one managed block of the loop owner's `~/.ssh/authorized_keys`, keeping the lines outside it; write each peer's host key into one managed block of `/etc/ssh/ssh_known_hosts`; write `/etc/ssh/ssh_config.d/lagrange-fleet.conf` using the fleet key for the peers' addresses; and write the seats file `/etc/lagrange/heavy-seats.exs` when the host has seats. A second converge SHALL change nothing.

#### Scenario: the links are installed once {#deployment/FR-480/S1}
- **GIVEN** an owner whose `authorized_keys` holds a person's key, and fleet values with one authorized line, one peer and seats
- **WHEN** the role's fleet tasks converge twice
- **THEN** the key exists, the person's key and the authorized line are in `authorized_keys`, the peer's host key is in the known hosts file, the ssh config names the peer with the fleet key, the seats file holds the seats, and the second converge changes nothing

### Requirement: `deployment/FR-481` - one command adds a host to the fleet

`mix host.fleet add NAME OWNER@ADDRESS --role loop|check --products A,B --dir PATH`, run in a host repository that names a fleet or with `--fleet FILE`, SHALL scan the host's ed25519 key, add the row to the fleet file, add `fleet:` to the new host repository's `ops/host.exs` when it names none, converge the new host, record the public half of its `/etc/lagrange/fleet.key` as the row's `fleet_key`, and then converge every other host in the fleet that shares a product with it, reporting one row per step. A name already in the fleet SHALL be refused before anything is written or run. A name that is not a host of the new host repository's inventory SHALL be refused the same way, naming the inventory's hosts.

#### Scenario: a check host joins two loop hosts {#deployment/FR-481/S1}
- **GIVEN** a fleet with loop hosts `dev` (lagrange) and `other` (axonn)
- **WHEN** `mix host.fleet add check gate@10.0.0.9 --role check --products lagrange --dir ../check` runs with scripted scans, converges and key reads
- **THEN** the fleet holds the `check` row with its host and fleet keys, `../check/ops/host.exs` names the fleet, `check` is converged, then `dev`, and `other` is not

#### Scenario: a name already in the fleet is refused {#deployment/FR-481/S2}
- **GIVEN** a fleet holding `dev`
- **WHEN** `mix host.fleet add dev ...` runs
- **THEN** it exits non-zero naming `dev`, and the fleet file is unchanged and nothing is scanned or converged

#### Scenario: a name the inventory does not hold is refused {#deployment/FR-481/S3}
- **GIVEN** a fleet and a new host repository whose inventory lists the loop host `check-9`
- **WHEN** `mix host.fleet add check ...` runs for that repository
- **THEN** it exits non-zero naming `check` and `check-9`, and the fleet file is unchanged and nothing is scanned or converged

### Requirement: `deployment/FR-2027` - a landing's light gate starts on its own idle floor

`lagrange-lane-gate REPO GATE --class land` SHALL start a light gate (a precommit, a precommit step, a files gate or a mix
gate) while the host's idle cores, the cores less the one-minute load, are at or over `LANE_GATE_LAND_FLOOR`, default 2,
instead of `LANE_GATE_FLOOR` (`deployment/FR-370`). A `LANE_GATE_LAND_FLOOR` above `LANE_GATE_FLOOR` SHALL count as
`LANE_GATE_FLOOR`. Every other light gate SHALL keep `LANE_GATE_FLOOR`, and a heavy gate of any class SHALL keep its load
ceiling and the seat heavy gates leave to light runs (`deployment/FR-527`). A refusal for the idle cores SHALL name the
setting whose floor refused. `seats --class land` SHALL count free seats against the landing floor; `seats` alone SHALL
keep `LANE_GATE_FLOOR`.

#### Scenario: a landing's light gate runs on a busy host {#deployment/FR-2027/S1}
- **GIVEN** 16 cores, a one-minute load of 13, `LANE_GATE_FLOOR=4` and `LANE_GATE_LAND_FLOOR=2`
- **WHEN** a precommit arrives with `--class land`, and again without a class
- **THEN** the landing's precommit runs in a seat, the other exits 75 naming 3 idle cores and `LANE_GATE_FLOOR` of 4,
  and `seats --class land` counts the free seats while `seats` counts none

#### Scenario: a landing's heavy gate keeps its ceiling {#deployment/FR-2027/S2}
- **GIVEN** a five-minute load at the ceiling of 16 cores
- **WHEN** a prepush arrives with `--class land`
- **THEN** it exits 75 naming the load and the ceiling and starts nothing

#### Scenario: the landing floor never exceeds the floor {#deployment/FR-2027/S3}
- **GIVEN** 16 cores, a one-minute load of 11, `LANE_GATE_FLOOR=4` and `LANE_GATE_LAND_FLOOR=8`
- **WHEN** a precommit arrives with `--class land`
- **THEN** it runs in a seat on 5 idle cores, as under a landing floor of 4

### Requirement: `deployment/FR-484` - the fleet writes a workstation's seats

`mix host.fleet seats`, run where `mix host.fleet` finds the fleet, SHALL write `$XDG_CONFIG_HOME/lagrange/heavy-seats.exs`, else `~/.config/lagrange/heavy-seats.exs`, in the format of `testing/FR-1437`, naming each check host of the fleet as a seat of each product it holds, with the check host's mirror as the seat's `remote`. A fleet's `workstations` rows, each a `name` and a public `key`, SHALL be authorized with `restrict` on every check host by `LagrangeHost.Fleet.derive/2`, and on no loop host.

#### Scenario: the workstation's seats are the fleet's check hosts {#deployment/FR-484/S1}
- **GIVEN** a fleet with a loop host `dev` (lagrange) and check hosts `a` (lagrange, resher) and `b` (lagrange)
- **WHEN** `mix host.fleet seats` runs with `XDG_CONFIG_HOME` set to a scratch directory
- **THEN** the file there names `a` and `b` for lagrange and `a` for resher, and `dev` for none

#### Scenario: a workstation's key reaches the check hosts only {#deployment/FR-484/S2}
- **GIVEN** a fleet with a workstation row `mac` and the hosts of S1
- **WHEN** the values of `a` and `dev` are derived
- **THEN** `a` authorizes `mac`'s key with `restrict`, and `dev` does not authorize it

### Requirement: `deployment/FR-2302` - a mirror forwards to the fleet's next holders only

`LagrangeHost.Fleet` SHALL derive, per mirror, the list of hosts that hold the product next in the chain. The generated `post-receive` SHALL forward every head and tag to exactly that list. The converge SHALL print the list per mirror and SHALL remove, with a printed line naming it, a forward target the fleet did not derive.

#### Scenario: the primary forwards to the CI mirror {#deployment/FR-2302/S1}
- **GIVEN** a fleet whose primary `a` is followed by `b` for product `p`, and no row naming any other host
- **WHEN** the playbook renders `a`'s `post-receive` for `p`
- **THEN** it forwards to `b` and to no other host

#### Scenario: a forward the fleet does not name is removed {#deployment/FR-2302/S2}
- **GIVEN** a mirror whose hook forwards to a host the fleet does not list
- **WHEN** the converge runs
- **THEN** the hook no longer forwards there and the output names the removed target

### Requirement: `deployment/FR-2303` - claims and ids go to the primary

The `claims` and `ids` remotes of a checkout on a fleet host SHALL be the git primary's mirror of the product, whichever mirror the checkout's `origin` is. A push of `refs/claims/*` or `refs/ids/*` to a forward target SHALL be refused naming the primary's URL, and a claim take SHALL use the primary's remote.

#### Scenario: a claim reaches the primary {#deployment/FR-2303/S1}
- **GIVEN** a lane checkout on the CI host whose `origin` is the CI mirror, and a fleet whose primary is `a`
- **WHEN** the converge sets the checkout's remotes and `ChangeClaim.take` pushes a claim
- **THEN** the push goes to `a`'s mirror and succeeds

#### Scenario: a target names the primary {#deployment/FR-2303/S2}
- **GIVEN** an armed forward target
- **WHEN** a push of `refs/claims/x` arrives without a listed forwarder's option
- **THEN** it is refused with a line naming the primary's URL

### Requirement: `deployment/FR-9393` - the loop host's long walks never overlap, are bounded per hour and resume where they stopped

`lagrange-health-units --disk` and `lagrange-disk-keeper` SHALL each hold the file lock `LAGRANGE_WALK_LOCK` (default `/run/lagrange-walk.lock`) while they run. A disk pass that finds it held SHALL write `skipped: another walk holds LOCK`, exit 0 and not stamp `.stamp-disk`. A keeper pass SHALL wait for it up to `LAGRANGE_WALK_LOCK_WAIT` (900) seconds and exit 75 past that.

The disk pass SHALL measure the seat whose last line is oldest first, SHALL stop measuring when `LAGRANGE_WALK_SECONDS` (300) has passed or `LAGRANGE_WALK_HOUR_SECONDS` (540) less what the hour's earlier passes spent (`DIR/.walk-budget-disk`) is used, and SHALL print and keep the last line of each seat it did not measure. Its first measured tree SHALL be allowed to run to 600 s or the budget left. The keeper's reclaim (`deployment/FR-9183`) SHALL walk one top entry of a home at a time, starting at the entry the last pass stopped in (`LAGRANGE_DISK_KEEPER_STATE`), SHALL stop between entries and records after `LAGRANGE_DISK_KEEPER_WALL` (540) seconds, and SHALL reclaim the lagrange-mix deps caches of a home only in a pass that has walked all its entries since the round began; `lagrange-mix` SHALL mark the deps cache of each run as used now, so a cache taken up during a round is not quiet. Each pass SHALL do at least one seat, entry or record.

#### Scenario: another walk holds the lock {#deployment/FR-9393/S1}
- **GIVEN** a process holds the walk lock and a lane-gate seat is unmeasured
- **WHEN** the disk pass runs
- **THEN** it prints `skipped: another walk holds`, runs no `du` and writes no seatdisk file

#### Scenario: a disk pass past its deadline resumes with the seat it left {#deployment/FR-9393/S2}
- **GIVEN** two seats and `LAGRANGE_WALK_SECONDS=0`
- **WHEN** the pass runs twice
- **THEN** the first measures one seat and the second measures the other, and the file then holds both lines

#### Scenario: a seat the pass did not reach keeps its last line {#deployment/FR-9393/S3}
- **GIVEN** two measured seats past their hour and `LAGRANGE_WALK_HOUR_SECONDS=0`
- **WHEN** the pass runs
- **THEN** no `du` runs and the file still holds both seats' last lines

#### Scenario: the keeper waits for the lock {#deployment/FR-9393/S4}
- **GIVEN** a process holds the walk lock and `LAGRANGE_WALK_LOCK_WAIT=1`
- **WHEN** the keeper runs
- **THEN** it exits 75, names the skipped pass and removes nothing

#### Scenario: the keeper's reclaim resumes where it stopped {#deployment/FR-9393/S5}
- **GIVEN** a home under the floor with dead and quiet entries in several top entries and `LAGRANGE_DISK_KEEPER_WALL=0`
- **WHEN** the keeper runs once, then repeatedly
- **THEN** the first pass leaves later entries alone and writes a cursor, and the passes together remove every dead and quiet path and keep every live one

### Requirement: `deployment/FR-9174` - a lane-gate claim is admitted by measured resources

While `/proc/pressure/memory` (or `LAGRANGE_LANE_GATE_MEM_PRESSURE`) and two `cpu` readings of `/proc/stat` (or `LAGRANGE_LANE_GATE_STAT`) are readable, `lagrange-lane-gate` SHALL admit a claim that has a free seat only while: the memory pressure `full avg10` is under `LANE_GATE_MEM_FULL_AVG10` (default 5); `MemAvailable` less `LANE_GATE_MEM_RESERVE_MB` is at least the run's expected peak of `deployment/FR-1586`, with no growth still due counted; and the idle cores less the cores still due to admitted runs are at least the run's weight. The idle cores SHALL be the vCPUs times the idle and iowait share of all ticks between the two readings, steal counted busy. The cores still due SHALL sum, over the live admitted runs of the account's repositories, each one's cost, or its gate's budget weight when its cost is 0, less its unit's CPU seconds over its seconds since admission, at least 0. The weight SHALL be the gate's measured cost (`testing/FR-1571`), else `LANE_GATE_LIGHT_WEIGHT` or `LANE_GATE_HEAVY_WEIGHT`, and for a light gate of class `land` or `main` at most `LANE_GATE_LAND_FLOOR`. On that path the cost reservation, the CPU pressure bound, the idle floor and the load ceiling SHALL NOT apply, and `LANE_GATE_SEATS` and `LANE_GATE_LAND_SEATS` SHALL. A refused claim SHALL end its line with "; the host is busy" and exit 75 or wait as every host refusal does, starting nothing.

#### Scenario: idle cores admit whatever the CPU pressure and the load {#deployment/FR-9174/S1}
- **GIVEN** 64 vCPUs, 32 idle cores between the readings, `full avg10` 0.00, `MemAvailable` 30000 MB, CPU pressure `some avg60` 35.00 and a load of 134
- **WHEN** a precommit is claimed
- **THEN** it runs

#### Scenario: memory pressure at the bound refuses {#deployment/FR-9174/S2}
- **GIVEN** every core idle, `MemAvailable` 60000 MB and `full avg10` 5.00
- **WHEN** a precommit is claimed
- **THEN** it exits 75 with "memory pressure 5.00 at or over the bound 5 (full avg10); the host is busy" and nothing starts

#### Scenario: stolen ticks and the cores still due hold a claim back {#deployment/FR-9174/S3}
- **GIVEN** 64 vCPUs whose ticks between the readings are 35% idle and 35% stolen, and an admitted prepush of cost 20 admitted 100 s ago whose unit used no CPU
- **WHEN** a precommit is claimed
- **THEN** it exits 75 with "22.40 idle cores of 64 vCPUs less 20 still due to admitted runs, under the weight 4 of demo precommit; the host is busy"
- **AND** once that unit has used 1500 CPU seconds, the precommit runs

#### Scenario: a light landing needs only its floor {#deployment/FR-9174/S4}
- **GIVEN** 3 idle cores and `LANE_GATE_LAND_FLOOR` 2
- **WHEN** a lane precommit and then a precommit of `--class land --urgent` are claimed
- **THEN** the lane one exits 75 naming 3.00 idle cores under the weight 4, and the landing runs

#### Scenario: the admission matches its rule on every reading {#deployment/FR-9174/S5}
- **GIVEN** any idle and stolen share, `MemAvailable` from 0 to 30000 MB and `full avg10` from 0.00 to 10.00, no admitted run and no history
- **WHEN** `admission precommit` is asked
- **THEN** it exits 0 exactly when `full avg10` is under 5, `MemAvailable` is at least 10240 MB and the idle cores are at least 4, else 75

### Requirement: `deployment/FR-9175` - the memory pressure bound is a role setting

The `loop_host` role SHALL take `lagrange_loop_lane_gate_mem_full_avg10` (default 5), a number over 0 and at most 100, and SHALL write it as `LANE_GATE_MEM_FULL_AVG10` into every `lane-gate-REPO.env`; any other value SHALL fail the play before the env files are written, naming the variable.

#### Scenario: the bound renders and a bad one fails {#deployment/FR-9175/S1}
- **GIVEN** a converge with `lagrange_loop_lane_gate_mem_full_avg10` of 0, 101 or `high`, and one with the default
- **WHEN** the play runs
- **THEN** the first three fail naming the variable and write no `lane-gate-demo.env`, and the last writes `LANE_GATE_MEM_FULL_AVG10=5`

### Requirement: `deployment/FR-9360` - a loop host on a rotational disk keeps its write settings

The `loop_host` role SHALL read whether the root mount's disk is rotational
(`lsblk -ndo ROTA`, its `queue/rotational`). Only then SHALL it keep the
root mount's fstab options with `noatime`, `lazytime` and `commit=60` in
place of any atime, lazytime or commit option, the writeback settings
`vm.dirty_expire_centisecs=12000`, `vm.dirty_writeback_centisecs=1500`,
`vm.dirty_ratio=40` and `vm.dirty_background_ratio=10` in
`/etc/sysctl.d/60-lagrange-io.conf`, and `core.fsync=committed` in each
mirror's config, and compressed swap in memory (zswap, the compressor and
pool share of role `confinement`) ahead of its swap file, applying a changed mount or sysctl file at once; a second
converge SHALL change nothing. On any disk a root timer SHALL remove each
`gl-*` directory at the top of `/tmp` unchanged for 720 minutes, hourly.

#### Scenario: a rotational root disk takes the settings once {#deployment/FR-9360/S1}
- **GIVEN** a root disk whose `queue/rotational` is 1 and an fstab root line with `errors=remount-ro,relatime`
- **WHEN** the role converges twice
- **THEN** the root line holds `errors=remount-ro,noatime,lazytime,commit=60`, the sysctl file the four settings, each mirror `core.fsync=committed`, zswap is on, the root is remounted and the sysctl file loaded once, and the second converge changes nothing

#### Scenario: another disk takes none of them {#deployment/FR-9360/S2}
- **GIVEN** a root disk whose `queue/rotational` is 0
- **WHEN** the role converges
- **THEN** the fstab, the sysctl directory and the mirrors are untouched, and the sweep timer is enabled

#### Scenario: the sweep removes a run directory left 12 hours {#deployment/FR-9360/S3}
- **GIVEN** `/tmp/gl-old` 13 hours old, `/tmp/gl-new` new and `/tmp/loop-base-old` 13 hours old
- **WHEN** the sweep's service runs
- **THEN** `gl-old` is gone and the other two stay

### Requirement: `deployment/FR-9361` - a gate run writes no copy twice and leaves none behind

A step that reads the base tree of a checkout SHALL export it at most once
per base commit and account on a host, whichever seat, worktree or run asks,
SHALL write no archive file beside the extracted tree, and SHALL reuse a
tree another run is exporting instead of exporting it again. A test run
SHALL remove the configuration folder it made for itself when its VM ends,
and the daily scratch sweep (`deployment/FR-357`) SHALL remove one a killed
run left.

#### Scenario: two checkouts at one base export it once {#deployment/FR-9361/S1}
- **GIVEN** two worktrees of one repository whose HEADs left the base at the same commit
- **WHEN** both ask for the base tree at once, and one asks again
- **THEN** all three answers name one directory, git exported the commit once, and no `.tar` file is left

#### Scenario: a test run leaves no configuration folder {#deployment/FR-9361/S2}
- **GIVEN** a test run that made its `lagrange-test-config-*` folder
- **WHEN** its VM ends
- **THEN** the folder is gone, and the sweep removes a day-old one of a killed run

### Requirement: `deployment/FR-9362` - a lane seat claim waits on IO pressure on a rotational disk

On a rotational root disk the role SHALL set `LANE_GATE_IO_FULL` (30). A
lane claim of `lagrange-lane-gate` SHALL then be refused with `io pressure P
at or over the bound B (full avg60); the host is busy` and exit 75 while
`/proc/pressure/io` `full avg60` is at or over it, and a heavy claim with
`--wait` SHALL wait it out in the heavy queue. A landing, a main prove and
a running seat SHALL not be held or touched, and with no bound nothing
changes. Lane prep (`Gatehouse.HeavyRun.Room`, kind `lane`) SHALL go on at
the seats' bound and wait at its own, 35; a turn SHALL not wait on IO.

#### Scenario: IO pressure at the bound refuses a lane claim {#deployment/FR-9362/S1}
- **GIVEN** a rotational host's settings and IO pressure `full avg60` 44.03, then 29.50
- **WHEN** a lane run claims a seat
- **THEN** the first exits 75 with `io pressure 44.03 at or over the bound 30 (full avg60); the host is busy` and starts nothing, and the second runs

#### Scenario: no bound, or a landing, is not held {#deployment/FR-9362/S2}
- **GIVEN** IO pressure `full avg60` 44.03
- **WHEN** a landing claims a seat, and a lane claims one with `LANE_GATE_IO_FULL` empty
- **THEN** both run

#### Scenario: lane prep goes on at the seats' bound {#deployment/FR-9362/S3}
- **GIVEN** IO pressure `full avg60` 30.0, 34.99, then 35.0
- **WHEN** `Gatehouse.HeavyRun.Room.held/3` is asked for a lane, and for a turn at 65.0
- **THEN** the lane is held only at 35.0 and the turn never

### Requirement: `deployment/FR-9171` - a claim takes a free seat on the bundle's lock first

A lane-gate claim SHALL take, among the free seats, first one whose clone is on the bundle's base and whose `deps/.lock-hash` is the blob of the bundle's `mix.lock`; then one on that lock alone; then one on the base alone (`deployment/FR-1681`); then the first free seat. A bundle with no `mix.lock` SHALL skip the lock test.

#### Scenario: the seat on the bundle's lock {#deployment/FR-9171/S1}
- **GIVEN** two free seats on the bundle's base, the second one's `deps/.lock-hash` the blob of the bundle's `mix.lock` and the first one's absent
- **WHEN** a precommit is claimed
- **THEN** it runs on seat 2

### Requirement: `deployment/FR-9173` - a lane-gate run's VMs share the host's cores by its weight

A lane-gate run SHALL start with `GATEHOUSE_BUDGET_CORES` the cores the entry counts and `GATEHOUSE_RUN_WEIGHT` the light weight of `lagrange_loop_lane_gate_budget` for a light gate and its heavy weight otherwise, so its VMs take the share `testing/FR-1478` and `testing/FR-1284` give. The `loop_host` role SHALL write both weights into `lane-gate-REPO.env`. A row's own environment SHALL come after them and win.

#### Scenario: a precommit gets the light weight {#deployment/FR-9173/S1}
- **GIVEN** the role's default budget, light weight 4 and heavy weight 13
- **WHEN** a precommit runs
- **THEN** `lane-gate-REPO.env` holds both weights and the gate sees `GATEHOUSE_RUN_WEIGHT=4` and a positive `GATEHOUSE_BUDGET_CORES`

### Requirement: `deployment/FR-1935` - the forward moves public main and green by fast-forward only

The mirror's `post-receive` hook of the `loop_host` role SHALL push
`refs/heads/main` and `refs/heads/green` to a row's forward URL without a
forced update, and SHALL keep the forced refspec for every other head and
for tags. When the remote refuses the update of `main` or `green` as a
non-fast-forward, the hook SHALL write the line
`REF<TAB>PUBLIC<TAB>refused: public moved<TAB>TIME` to `forward.state`,
write `forward-diverged` holding the public and the mirror commit, leave
the public ref as it was, and exit 0. The hook SHALL NOT pass `--force`,
`--force-with-lease` or a `+` refspec for `main` or `green`.

#### Scenario: a mirror main ahead of the public main fast-forwards it {#deployment/FR-1935/S1}
- **GIVEN** a rendered hook for a row whose forward URL is a bare repository at commit A, and a mirror whose `main` and `green` are at B, a descendant of A
- **WHEN** a push of `main` to the mirror runs the hook with `LAGRANGE_FORWARD_WAIT` set
- **THEN** the forward repository's `main` is B and `forward.state` holds `refs/heads/main`, B and `ok`

#### Scenario: a public main that moved is never overwritten {#deployment/FR-1935/S2}
- **GIVEN** the same row whose forward repository's `main` is C, a commit the mirror does not hold
- **WHEN** a push of `main` to the mirror runs the hook
- **THEN** the forward repository's `main` is still C, `forward.state` holds `refused: public moved` with C, `forward-diverged` names C and the mirror's `main`, and the hook exits 0

#### Scenario: no forced refspec names main or green {#deployment/FR-1935/S3}
- **GIVEN** the template rendered for a Lagrange row and for a RESHER row, each with a forward URL
- **WHEN** the rendered scripts are read
- **THEN** neither holds `--force`, `--force-with-lease`, `+refs/heads/main` or `+refs/heads/green`, and the forced head refspec excludes `refs/heads/main` and `refs/heads/green`

### Requirement: `deployment/FR-1936` - public commits come into the trunk through the mirror

At each watch tick, for each repository row with a forward URL, the watch
SHALL fetch the public `main` into `refs/public/main` of the loop's
checkout, read only. When that commit holds commits the mirror's `main`
lacks, the watch SHALL keep one inbox item keyed `public-ahead:REPO`,
addressed to the orchestrator, naming the public and the mirror commit,
their merge base and the count of commits only on each side, and SHALL
push `train/public-SHA12`, SHA12 the first twelve digits of the public
commit, to the mirror once per public commit. The item SHALL close at the
first tick whose mirror `main` holds the public commit. A failed fetch
SHALL record a `public_check` event with the reason and open no item.

#### Scenario: public commits open one item and one train branch {#deployment/FR-1936/S1}
- **GIVEN** a fixture mirror at B and a fixture public repository at C, with merge base A, two commits only on the public side and three only on the mirror side
- **WHEN** two watch ticks run
- **THEN** one item `public-ahead:fixture` names C, B, A, 2 and 3, and the mirror holds `train/public-` with C's first twelve digits, pushed once

#### Scenario: an item closes when the mirror holds the public commit {#deployment/FR-1936/S2}
- **GIVEN** the item of S1, then the mirror's `main` moved to a merge holding C
- **WHEN** the next tick runs
- **THEN** the item is closed and no new train branch is pushed

#### Scenario: a failed public fetch is recorded, not an item {#deployment/FR-1936/S3}
- **GIVEN** a row whose forward URL refuses the connection
- **WHEN** the tick runs
- **THEN** one `public_check` event names the row and the reason, and no item opens

### Requirement: `deployment/FR-2028` - the lane gate records each run per seat and finds a diverged seat

Each lane-gate run that ends SHALL append one row to REPO's seat log with its time, seat, gate, tree, exit and failed
steps. A red run's seat SHALL be suspect when a step it failed passed for the same tree on another seat in that log, or
when its run log matches the dependency error pattern of the seat settings. A red whose failed steps fail on every seat
that ran the tree SHALL NOT make a seat suspect.

#### Scenario: each run leaves one row naming its seat {#deployment/FR-2028/S1}
- **GIVEN** two seats of a repository and a red precommit on seat 2 whose verdict line names `gettext`
- **WHEN** the run ends
- **THEN** the seat log holds one row with seat 2, the gate, the tree, exit 1 and `gettext`

#### Scenario: the same tree green elsewhere makes the seat suspect {#deployment/FR-2028/S2}
- **GIVEN** a seat log row of tree T green on seat 1
- **WHEN** a run of tree T on seat 2 fails `gettext`
- **THEN** seat 2 is suspect for `gettext`

#### Scenario: a dependency option error makes the seat suspect {#deployment/FR-2028/S3}
- **GIVEN** no other row of the tree
- **WHEN** a run's log holds `required :repo option not found`
- **THEN** its seat is suspect

#### Scenario: a red on every seat is no divergence {#deployment/FR-2028/S4}
- **GIVEN** a seat log row of tree T red on seat 1 on `credo`
- **WHEN** a run of tree T on seat 2 fails `credo` with no dependency error
- **THEN** no seat is suspect and nothing is rerun

### Requirement: `deployment/FR-1933` - a suspect seat is quarantined, healed under its lock and the run reruns once elsewhere

When a run's seat is suspect, the entry SHALL keep that seat's lock until its heal ends, SHALL remove only the seat
clone's root `_build/test` and each `packages/*/_build/test`, SHALL rerun the same bundle and gate once on another free
seat and exit with that run's status, and SHALL name both seats in its output and run log. A rerun SHALL NOT itself be
rerun.

#### Scenario: a diverged seat is healed and the verdict comes from another seat {#deployment/FR-1933/S1}
- **GIVEN** a suspect run on seat 2 and seat 1 free
- **WHEN** the entry ends the run
- **THEN** it prints `lane-gate: seat 2 of REPO diverged on gettext; healed; rerun on seat 1` and exits with seat 1's status

#### Scenario: the heal removes the test builds only {#deployment/FR-1933/S2}
- **GIVEN** seat 2's clone with `deps`, `_build/dev`, `_build/test` and `packages/a/_build/test`
- **WHEN** seat 2 is healed
- **THEN** both `_build/test` trees are gone, `deps` and `_build/dev` and every other seat's files are kept

#### Scenario: a quarantined seat takes no run {#deployment/FR-1933/S3}
- **GIVEN** seat 2 held by its heal
- **WHEN** another bundle claims a seat
- **THEN** it does not take seat 2 until the heal ended

#### Scenario: one rerun only {#deployment/FR-1933/S4}
- **GIVEN** a suspect run on seat 2 whose rerun on seat 1 is red on the same step
- **WHEN** the rerun ends
- **THEN** the entry exits with seat 1's red status, runs nothing more, and seat 2 is healed all the same

### Requirement: `deployment/FR-1934` - the lane gate reports seat health

`lagrange-lane-gate REPO seat-health` SHALL print, from the seat log, each seat's divergence events in the last 7 days
and, for each event, the minutes from its first suspect row to its heal row, without taking a seat or running a gate.

#### Scenario: events and minutes per seat {#deployment/FR-1934/S1}
- **GIVEN** a seat log with seat 2 suspect at 03:47 and healed at 03:55, and no event on seat 1
- **WHEN** `seat-health` runs
- **THEN** it prints seat 2 with 1 event of 8 minutes, seat 1 with 0 events, and no seat lock was taken

### Requirement: `deployment/FR-533` - a detached lane-gate run that cannot start now waits in arrival order

When `lagrange-lane-gate REPO GATE --detach < BUNDLE` finds every lane-gate
seat of REPO held, or the load over the ceiling of `deployment/FR-449`, it
SHALL NOT refuse the run.

Instead it SHALL:
- Keep the bundle in the run's directory, as `deployment/FR-482` does.
- Write the run into REPO's queue on the host, stamped with its arrival
  time.
- Print `lane-gate: run ID of REPO queued N`, where N is the run's place,
  and exit 0.

When a seat frees and the load is under the ceiling, the queued run that
arrived first SHALL take the seat and run as a detached run. The aged heavy
run of `deployment/FR-449` SHALL still go before it. No later entry,
detached or attached, SHALL take a free seat while an earlier queued run of
the same repository can take it.

A detach of the same REPO, GATE and tree as a queued run SHALL print that
run's id and place and SHALL NOT write a second queue entry. A tree that is
already running SHALL be joined as `deployment/FR-447` says.

An entry started without `--detach` SHALL refuse with exit 75 as before.

#### Scenario: a detach behind held seats is queued and runs in its turn {#deployment/FR-533/S1}
- **GIVEN** `demo` with 2 lane-gate seats, both held by gates that run for 4 s
- **WHEN** trees A and then B are sent with `--detach`, 1 s apart
- **THEN** each entry exits 0 at once, printing `queued 1` for A and `queued 2` for B. When the first seat frees, A takes it, and B takes the next one

#### Scenario: a later entry does not pass a queued run {#deployment/FR-533/S2}
- **GIVEN** the held seats of S1 and tree A queued
- **WHEN** an attached entry for tree C arrives after A, and a seat frees
- **THEN** A takes the seat, and C is refused with exit 75 naming the holders

#### Scenario: the same tree is queued once {#deployment/FR-533/S3}
- **GIVEN** tree A queued as run R
- **WHEN** A is sent with `--detach` twice more
- **THEN** both entries print `lane-gate: run R of demo queued 1`, and the queue holds one entry for A

#### Scenario: a load over the ceiling queues too {#deployment/FR-533/S4}
- **GIVEN** a free seat and a five-minute load of 58 against a ceiling of 48
- **WHEN** tree A is sent with `--detach`
- **THEN** the entry prints `queued 1` and exits 0, and A starts once the load is under 48

### Requirement: `deployment/FR-534` - a queued lane-gate run is shown, can be cancelled and is bounded

The state line of `deployment/FR-483` SHALL read `queued N` for a queued
run, N being its current place. `lagrange-lane-gate REPO attach ID` on a
queued run SHALL print that line each time the place changes, and then
follow the run as it does now.

`lagrange-lane-gate REPO cancel ID` SHALL remove a queued run from the
queue, write `exit 130` and the state `cancelled` to its directory, and exit
0. On a running run it SHALL stop it as the wall time of
`deployment/FR-448` does.

A queued run that no client asked for within `LANE_GATE_MAX_QUEUE_S` (3600
when unset, from `lane-gate-<repo>.env`) SHALL leave the queue with `exit 75`
and the state `expired`, naming the holders it waited on. A live client
attached to the run, a `status ID` and a second detach of its gate and tree
each ask for it; an attach whose client is gone SHALL end and ask no more. A
run that is asked for SHALL keep its place whatever its age.

`lagrange-lane-gate REPO heavy status` SHALL list REPO's queued runs, each
with its id, tree, gate, place and age.

#### Scenario: status and attach show the place {#deployment/FR-534/S1}
- **GIVEN** trees A and B queued as R1 and R2 behind held seats
- **WHEN** `status R2` is asked, then R1 takes a seat, then `status R2` is asked again
- **THEN** it prints `queued 2`, then `queued 1`, each time exiting 0

#### Scenario: a cancel removes a queued run {#deployment/FR-534/S2}
- **GIVEN** R1 and R2 queued
- **WHEN** `cancel R1` is run
- **THEN** it exits 0, `status R1` prints `cancelled`, R2 prints `queued 1`, and R1 never starts

#### Scenario: an old queued run expires {#deployment/FR-534/S3}
- **GIVEN** `LANE_GATE_MAX_QUEUE_S=2` and R1 queued behind seats held for 5 s, with no client that asks for it
- **WHEN** 3 s pass
- **THEN** R1 leaves the queue with exit 75 and the state `expired`, naming the holders, and `attach R1` exits 75

#### Scenario: a run a client waits on keeps its place {#deployment/FR-534/S4}
- **GIVEN** `LANE_GATE_MAX_QUEUE_S=3`, R1 queued with a client attached and R2 queued behind it, sent again every 1.5 s and then attached to
- **WHEN** a seat frees after 6 s
- **THEN** R1 takes the seat and its client exits as it does, and R2 kept its place and runs after it

### Requirement: `deployment/FR-535` - a gate VM outside every unit is named and ended

On a host with lane-gate seats, each lane-gate entry and each
`lagrange-lane-gate REPO heavy status` SHALL look for strays. A stray is a
VM of the gate account with all of these true:
- It runs `mix` with a gate or test task (`precommit`, `prepush`,
  `gatehouse.step` or `test`).
- It belongs to no lane-gate, prepush, heavy-run or loop unit.
- Its parent process is PID 1, so whatever started it is gone.

`heavy status` SHALL list each stray with its PID, working directory, age
and CPU share. A stray older than `LANE_GATE_MAX_S_HEAVY` SHALL be sent
TERM, and KILL 30 s later if it is still running. A line naming its PID,
directory and age SHALL be written to the lane gate's log.

A VM whose starter is still alive SHALL NOT be touched, whatever its age.

#### Scenario: an old stray is named and ended {#deployment/FR-535/S1}
- **GIVEN** `LANE_GATE_MAX_S_HEAVY=2` and a fixture `mix precommit` VM of the account, outside every unit, whose parent is PID 1 and which is 3 s old
- **WHEN** `heavy status` runs and then an entry starts
- **THEN** status lists it with its directory and age, the entry ends it with TERM, and the log holds a line naming it

#### Scenario: a VM whose starter is alive is left alone {#deployment/FR-535/S2}
- **GIVEN** the VM of S1, but with its starting shell still alive
- **WHEN** an entry starts
- **THEN** the VM keeps running, and status lists it as outside every unit with its starter's PID

### Requirement: `deployment/FR-9176` - memory pressure on a loop host ends a seat run before a watch

The `loop_host` role SHALL give each watched row's loop unit `ManagedOOMPreference=avoid` and a `MemoryMin` of
`lagrange_loop_watch_memory_min_pct` (2) percent of physical memory, and SHALL hold the sum over the watched rows as
`MemoryMin` on the owner's `app.slice`, `user@UID.service`, `user-UID.slice` and `user.slice`. It SHALL fail the play,
naming the floor and the ceiling, when that sum is not under `app.slice`'s `MemoryHigh`, before it writes a slice.
`lagrange-runs.slice` SHALL carry `ManagedOOMPreference=prefer`, which each lane-gate seat run takes from its slice
(a user manager refuses that property on a transient unit), and a seat run SHALL carry `OOMScoreAdjust=500`. A row without watch SHALL keep no such drop-in. This is the loop host's part of
`deployment/FR-017`.

#### Scenario: the watches' floor holds up to user.slice {#deployment/FR-9176/S1}
- **GIVEN** two watched rows and one row without watch
- **WHEN** the role writes the account's slices
- **THEN** `app.slice` and the drop-ins of `user.slice`, `user-UID.slice` and `user@UID.service` set `MemoryMin=4%`,
  `lagrange-runs.slice` sets `ManagedOOMPreference=prefer`, the system manager reloads, and a second converge reports
  no change

#### Scenario: a floor that does not fit is refused {#deployment/FR-9176/S2}
- **GIVEN** two watched rows at 30% each and `app.slice`'s `MemoryHigh` of 50%
- **WHEN** the role writes the account's slices
- **THEN** the play fails naming 60% and 50%, and no slice file is written

#### Scenario: a watched loop unit is the one oomd avoids {#deployment/FR-9176/S3}
- **GIVEN** a watched row and a row without watch, each with its loop unit
- **WHEN** the role converges the owner's checkouts
- **THEN** the watched unit's drop-in sets `ManagedOOMPreference=avoid` and `MemoryMin=2%`, and the other unit has none

### Requirement: `deployment/FR-2638` - a lane-gate run waits while memory is pressed

While `/proc/pressure/memory` is readable, `lagrange-lane-gate` SHALL refuse a claim with "memory pressure P over the
bound B (full avg10); the host is busy" while its `full avg10` is over `LANE_GATE_MEM_PRESSURE`, default 10, rendered
from `lagrange_loop_lane_gate_mem_pressure` (a number over 0 and at most 100). The refusal SHALL be a host refusal as
in `deployment/FR-1586`: exit 75 starting nothing, which a client with `--wait`, a landing and the prove of main wait
out. A heavy claim with `--wait` SHALL wait in the heavy queue while memory is pressed, at most
`LANE_GATE_LOAD_WAIT_S`, and say it waits on the memory pressure.
The figure SHALL count as 0.00 while one unit of `lagrange-runs.slice` in use at 95% or more of its own `memory.high` or
`memory.max` has a `full avg10` at least as high: the kernel slows that unit alone, and memory is not short for others.
The refusals on free memory (`deployment/FR-9337`) and on the slice's room (`deployment/FR-9392`) SHALL stand.

#### Scenario: a claim waits out memory pressure {#deployment/FR-2638/S1}
- **GIVEN** a converged lane gate and `full avg10` of 39.12
- **WHEN** a precommit arrives, and again at `full avg10` of 10.00
- **THEN** the first exits 75 naming 39.12 and the bound 10 and starts nothing, the second runs in a seat of `lagrange-runs.slice` whose unit
  carries `OOMScoreAdjust=500` and no `ManagedOOMPreference` of its own

#### Scenario: a heavy run with --wait waits in the heavy queue {#deployment/FR-2638/S2}
- **GIVEN** `full avg10` of 25.00
- **WHEN** a prepush arrives with `--wait`
- **THEN** it says it waits in the heavy queue on the memory pressure and runs once `full avg10` falls under the bound,
  and with `LANE_GATE_LOAD_WAIT_S=2` it exits 75 after 2 s, starting nothing

#### Scenario: a run at its own cap holds back no other claim {#deployment/FR-2638/S3}
- **GIVEN** a host `full avg10` of 15.68, free memory over the floor, and a unit of the slice at its `memory.high` with a
  `full avg10` of 53.53
- **WHEN** a precommit arrives, and again with that unit under its cap, or with its `full avg10` at 12.00
- **THEN** the first runs, and the other two exit 75 naming 15.68 and the bound 10

### Requirement: `deployment/FR-2217` - a whole proof cut short is no verdict on main

When the prepush `lagrange-green` waits on ends with exit 124, at a deadline
or stopped as hung, `lagrange-green` SHALL print a line naming the short sha
and `deadline, not a verdict`, SHALL write neither `lagrange-green-failed`
nor `lagrange-green-full`, SHALL leave `green`, and SHALL exit 75, so the
next run proves the same tip. Every other non-zero exit SHALL still mark main
red as `deployment/FR-258` and `deployment/FR-295` say.

#### Scenario: a proof that ends with 124 marks nothing red and is proved again {#deployment/FR-2217/S1}
- **GIVEN** a mirror whose `main` has no `green`, and a prepush whose wait ends with 124
- **WHEN** `lagrange-green` runs, then runs again with a prepush that passes
- **THEN** the first run prints `deadline, not a verdict`, exits 75 and leaves no `lagrange-green-failed`, no `lagrange-green-full` and no lock; the second starts the proof of the same tip again, writes `passed` and moves `green`; a prepush that ends 1 still writes both files

### Requirement: `deployment/FR-1673` - the loop_host role runs the hourly canary

When `lagrange_hourly_canary_repo` names a `lagrange_loop_repos` row, the loop_host role SHALL refuse a name no row declares, SHALL seed the row's mirror (created by the role's mirror tasks) with the fixed canary change when it holds no branch, and only then, as the loop owner, and SHALL install a timer that every `lagrange_hourly_canary_every` (default hourly) reopens the change's one task with a commit whose subject is `canary: start` and the UTC time, leaving a round whose task is still open alone. The health pass's service SHALL pass `--slo` always and `--canary CHECKOUT:MIRROR` when the canary is named. An empty name SHALL install no canary.

#### Scenario: an empty mirror is seeded once {#deployment/FR-1673/S1}
- **GIVEN** an empty bare mirror
- **WHEN** the helper seeds it twice
- **THEN** it holds one commit with the canary task ticked, and the second call says it is seeded already

#### Scenario: a round is reopened once {#deployment/FR-1673/S2}
- **GIVEN** a seeded mirror
- **WHEN** the helper starts a round twice
- **THEN** the first call reopens the task with a `canary: start` commit and the second leaves the open round alone

#### Scenario: the health service names the canary {#deployment/FR-1673/S3}
- **GIVEN** the role played with `lagrange_hourly_canary_repo: canary`
- **WHEN** the health pass's service is written
- **THEN** its command ends with `--slo --canary` and the canary's checkout and mirror

### Requirement: `deployment/FR-1686` - the health collector reads restarts, agent sessions and the check hosts' load

The loop host's collector (`deployment/FR-1616`) SHALL write, besides its failed units and timers, `restarts-ACCOUNT.txt` for each loop account (one line per `lagrange-loop-*` unit that restarted in the last 15 min: the unit, the count and its last error line), `agents-host.txt` (`agents N`, the `claude` processes in a loop or answer unit) and `checkload-HOST.txt` for the check host of `/etc/lagrange/mix.env` (`coding-loop/FR-1920`) (`load L CPUS`). It SHALL read that load through `lagrange-lane-gate REPO load` with the check-host key, and that verb SHALL print the host's one-minute load and its CPUs and take no seat.

#### Scenario: the collector writes restarts, agents and the check host's load {#deployment/FR-1686/S1}
- **GIVEN** a journal with four restarts of a loop unit and an error line, one `claude` process in a loop unit and one outside, and a check host whose gate answers `3.5 64`
- **WHEN** the collector runs for dev1
- **THEN** it writes the unit, 4 and the error line, `agents 1` and `load 3.5 64`, and the lane gate's `load` prints the load and the CPUs

### Requirement: `deployment/FR-2219` - a restarted job engine resumes its queues

A release started with paused queues that has resumed them SHALL resume them again when its Oban instance restarts paused, unless it is holding for a sibling or draining.

#### Scenario: a resumed release runs its queue again after its Oban restarts paused {#deployment/FR-2219/S1}
- **GIVEN** a release whose drain resumed its paused queue
- **WHEN** its Oban instance is killed and restarts with the queue paused
- **THEN** a job inserted after the restart runs

### Requirement: `deployment/FR-2637` - a health pass finishes in seconds and the probes that walk a tree or cross the network run beside it

The health pass of `deployment/FR-1616` SHALL run only collector steps that do not walk a tree, cross the network or read the journal: failed, timers, agents, bare, lasterr, builds and fallback. Each step SHALL run under `LAGRANGE_HEALTH_STEP_SECONDS` (default 5). A step past that wall SHALL be its scope's `unread-SCOPE.txt`, naming the step and "timed out after N s". The collector SHALL run under `timeout lagrange_health_collector_wall_s` (default 20). The service's `TimeoutStartSec` SHALL be `lagrange_health_wall` (default `5min`), which bounds `mix lagrange.loop health`. Its `ExecStopPost` SHALL write the pass's `SERVICE_RESULT` to `DIR/.pass-result`.

The `loop_host` role SHALL install `lagrange-health-probe.service` and `lagrange-health-disk.service`, each with a timer that starts it again a set time after its last run ended (`lagrange_health_probe_every`, 1min, and `lagrange_health_disk_every`, 10min). Both SHALL run at Nice=19 and IOSchedulingClass=idle. The probe service SHALL grant the session records (`coding-loop/FR-1955`). It SHALL fetch the steward checkout's `origin/green` (`coding-loop/FR-1915`), and a failed fetch SHALL not stop it. It SHALL then run `lagrange-health-units --probe`, which writes restarts, units, seats, killed, checkload and checkhost in their existing formats. The disk service SHALL run `lagrange-health-units --disk`, which writes seatdisk (`coding-loop/FR-2242`, `coding-loop/FR-2633`) one tree at a time. Each mode SHALL write the Unix time it ended to `DIR/.stamp-probe` or `DIR/.stamp-disk`.

The pass SHALL write `slow-host.txt`, one line `KIND DETAIL` each:

- for a stamp older than `LAGRANGE_HEALTH_PROBE_BOUND` (600) or `LAGRANGE_HEALTH_DISK_BOUND` (10800) seconds;
- `pass ended RESULT` when `DIR/.pass-result` holds a result other than `success`.

A missing stamp SHALL be written with the pass's time. `mix lagrange.loop health` SHALL raise each line as `health:slow:KIND`, an alert item of `coding-loop/FR-1617`, and SHALL not fetch.

#### Scenario: the pass walks no seat {#deployment/FR-2637/S1}
- **GIVEN** an account home with `lane-gate/demo`, a git clone, a `du` on `PATH` that logs each call, and one `--disk` run that wrote its seat line
- **WHEN** the pass runs with `LAGRANGE_SEATDISK_SECONDS=0`
- **THEN** `du` was called once in all, `seatdisk-gate.txt` holds the `--disk` run's line, and the heartbeat is written

#### Scenario: a late stamp and a failed pass are slow lines {#deployment/FR-2637/S2}
- **GIVEN** a units directory with no stamp
- **WHEN** the pass runs, then runs again with `.stamp-probe` 900 s old, `.stamp-disk` 60 s old and `.pass-result` `timeout`, then with `.pass-result` `success` and a probe bound of 3600
- **THEN** `slow-host.txt` is empty, then holds `probe last finished 9NN s ago, over its bound of 600 s` and `pass ended timeout`, then is empty

#### Scenario: a step past its wall is unread {#deployment/FR-2637/S3}
- **GIVEN** a `ps` that sleeps 30 s and `LAGRANGE_HEALTH_STEP_SECONDS=1`
- **WHEN** the pass runs
- **THEN** it ends in under 10 s, `unread-host.txt` names `builds host: timed out after 1 s`, and the heartbeat is written

#### Scenario: the role walls the pass and installs the probe and disk services {#deployment/FR-2637/S4}
- **GIVEN** the role's variables for accounts `dev1` and `dev2`
- **WHEN** `health.yml` converges
- **THEN** the pass runs its collector under `timeout 20` and has `TimeoutStartSec=5min`, the step wall and the `ExecStopPost`, and no `--probe`. The probe service runs `--probe` and the green fetch, at idle I/O. The disk service runs `--disk` with the seat root, at nice 19 and idle I/O. The timers hold `OnUnitInactiveSec=1min` and `10min`

#### Scenario: each slow line is an alert {#deployment/FR-2637/S5}
- **GIVEN** a `slow-host.txt` with a `disk` line and a `pass ended timeout` line
- **WHEN** the health pass reads the units directory
- **THEN** it finds `health:slow:disk`, naming its age and bound and the disk service's journal, and `health:slow:pass`, naming the pass's journal

### Requirement: `deployment/FR-2300` - the disk keeper's log pass stays out of checkouts and build trees

The log step of `lagrange-disk-keeper` (`deployment/FR-1682`) SHALL look for `*.log` files at most three levels below each directory of `lagrange_disk_keeper_logs` and SHALL NOT enter a directory that holds a `.git` entry (a git checkout or worktree) nor one named `.git`, `deps`, `_build` or `node_modules`. Within those bounds it SHALL remove the same files as `deployment/FR-1682` (older than `lagrange_disk_keeper_log_days`), print the same MiB line, take a path that vanishes as no failure, and report a failure the same way.

#### Scenario: a lanes directory with a deep worktree {#deployment/FR-2300/S1}
- **GIVEN** under a log directory, 20-day-old logs at its top, in `tmp/lane/` and in `x/y/`, a log 1 day old at its top, a worktree `wt` holding a `.git` file, old logs in `wt`, `wt/a`, `wt/deps/x` and `wt/a/b/c/d/e`, an unreadable directory `wt/locked`, and old logs in `x/y/z`, `x/y/z/w`, `x/node_modules`, `x/_build` and `x/deps`
- **WHEN** the keeper runs
- **THEN** the three old logs near the top are gone, every other log remains, no step fails and no `Permission denied` is printed, so the worktree was not walked

### Requirement: `deployment/FR-12307` - a run cut before its end counts at the fallback of its gate at least

A run whose unit the host ended for memory SHALL hold `Finished with result: oom-kill` in its log and 1 in the OOM column
of its row, so that `stats` (`deployment/FR-9335`) counts it. Such a run, and one whose own cost counts a process the
kernel ended for memory while the run itself failed, SHALL exit 75, which is no verdict, with the log line `lane-gate:
seat N of REPO ended for memory, peak P MB, limit L MB of lagrange-runs.slice; no verdict, run it again`, or `limit the
memory of the host` where the slice has none to read. It SHALL name no red step, and its seat SHALL not be suspect for
it. A run that passed and one that the entry stopped SHALL keep their exit.

Where `deployment/FR-12301` reads the rows of `LANE_GATE_LOGS/runs.tsv`, a row whose OOM column holds `-`, which is a run that ended before its unit read its own cost, or a number over 0 SHALL count at its recorded memory or at the fallback of `deployment/FR-1586` for its gate, whichever is larger. A row of a run that ended by itself, and a row without that column, SHALL count as before.

#### Scenario: cut runs do not lower the expected memory {#deployment/FR-12307/S1}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous and `-` or 1 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 6144 MB`; with 7000 MB in those rows it says `under the peak 7000 MB`

#### Scenario: a run that ended by itself counts as recorded {#deployment/FR-12307/S2}
- **GIVEN** the same memory and rows with 0 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted

#### Scenario: a run the host ended for memory is named {#deployment/FR-12307/S3}
- **GIVEN** a `precommit` whose unit ends with the result `oom-kill`, and one whose unit ends with `timeout`, both with exit 1 and no cost of their own
- **WHEN** they end
- **THEN** the first exits 75, its log names the result, the limit and `no verdict, run it again` and no red step, and its row holds 1 in the OOM column; the second exits 1 and its row holds `-`; `stats` says `1 OOM-killed`

### Requirement: `deployment/FR-12306` - the steward's commands go through the mix of the loop host

On a loop host with a check host the role SHALL give the account of the steward the mix of the loop host (`deployment/FR-1676`) in its `~/.local/bin`, as it gives it to each loop account, so that a `mix` the steward's pass starts by name (`coding-loop/FR-12438`) is that mix also behind `mise exec`. On a loop host without a check host the role SHALL leave the account's `~/.local/bin` as it is.

#### Scenario: a mix the steward starts is the host's {#deployment/FR-12306/S1}
- **GIVEN** a loop host with a check host, converged with the steward enabled
- **WHEN** the steward's account starts `mix` with its `~/.local/bin` in front and the toolchain's directory after it
- **THEN** the mix of the loop host runs, not the toolchain's

#### Scenario: a host with no check host keeps the plain mix {#deployment/FR-12306/S2}
- **GIVEN** a loop host with no check host, converged with the steward enabled
- **WHEN** the steward's account starts `mix`
- **THEN** the toolchain's mix runs

### Requirement: `deployment/FR-12275` - the steward reads the host profile of the loops it serves

The loop_host role SHALL name the host profile it writes for the loops' owner in the steward's environment as `LAGRANGE_LOOP_HOST`, so that a steward pass reads the same `lane_reports` as the loops. A `LAGRANGE_LOOP_HOST` in `lagrange_steward_env` SHALL take its place.

#### Scenario: the steward's environment names the owner's profile {#deployment/FR-12275/S1}
- **GIVEN** a loop host whose loops run as `dev1`
- **WHEN** the role writes the steward's environment
- **THEN** it holds `LAGRANGE_LOOP_HOST=/home/dev1/.config/lagrange/loop_host.exs`, and a value of `lagrange_steward_env` comes after it

### Requirement: `deployment/FR-12276` - a seat's build reads the seat's own deps

Before `lagrange-lane-gate` starts a run, it SHALL lead each `priv`, `include` and `src` link of the seat's build that
leads to the same directory of the same dep outside the seat to that directory under the seat's own `deps`, when the
seat holds it, whether or not the old target still exists. It SHALL print how many links it moved, and nothing when it
moved none. A link that leads elsewhere SHALL stay as it is.

#### Scenario: a link into a removed deps cache {#deployment/FR-12276/S1}
- **GIVEN** a seat whose build links `html/priv` into a deps cache that was removed, `live/include` into one that stands, and `local/priv` to a directory that is no dep
- **WHEN** a run starts on the seat, and then a second one
- **THEN** both dep links lead to the seat's own `deps`, `local/priv` is unchanged, the first run says it moved 2 links and the second says nothing

### Requirement: `deployment/FR-12274` - a seat run commits as its sender and leaves a repository's own identity alone

`lagrange-mix` SHALL send the caller's git identity as a record of the run, never as `GIT_AUTHOR_*` or `GIT_COMMITTER_*`. The seat SHALL give it to the command as its global git configuration, which includes the global configuration of the seat's account, and SHALL remove that file when the command ends.

#### Scenario: a repository with its own identity keeps it {#deployment/FR-12274/S1}
- **GIVEN** a command that makes a repository, sets its `user.name` and `user.email` and commits
- **WHEN** it runs on a seat
- **THEN** the commit's author and committer are the repository's, the seat account's own settings still read, and neither variable is set

#### Scenario: a commit in the sent tree is the sender's {#deployment/FR-12274/S2}
- **GIVEN** a seat whose account has an identity of its own
- **WHEN** a command commits in the sent tree
- **THEN** the commit that comes back names the sender as author and committer

### Requirement: `deployment/FR-12291` - heavy timers of a loop host never start in the same minute

The `loop_host` role SHALL give each of its heavy timers (the canary, the repack, the disk keeper, the sweep of `/tmp`, the full proof, the dependency check, the seat prune, the scratch sweep, the waste pass and the two reviews) a start of its own, so that by the defaults no two of them, their random delay included, start in one minute of any day. A heavy timer with a random delay SHALL keep the same delay at every start.

#### Scenario: two heavy timers never share a minute {#deployment/FR-12291/S1}
- **GIVEN** the role's default schedules
- **WHEN** the timers are rendered
- **THEN** the minutes one heavy timer may start in hold no minute of another

#### Scenario: the accounts of one timer stay apart {#deployment/FR-12291/S2}
- **GIVEN** a heavy timer with a random delay, which each account has
- **WHEN** it is rendered
- **THEN** the delay is fixed for the host, the account and the timer

### Requirement: `deployment/FR-12292` - a self converge waits for free memory

Before it takes a request, `lagrange-self-converge` SHALL wait while the host's available memory is under `lagrange_loop_self_converge_free_mb` (default 4096), for at most `lagrange_loop_self_converge_wait_s` seconds (default 900), and SHALL then converge. It SHALL print one line when it starts to wait and one when it goes on, each with the memory it read. Memory it cannot read SHALL NOT make it wait. After the wait it SHALL take the newest request.

#### Scenario: a converge waits until memory is free {#deployment/FR-12292/S1}
- **GIVEN** a request and a host with 1000 MB available, under the bound of 4096 MB
- **WHEN** the available memory rises over the bound
- **THEN** the play runs once, for the newest request, and the log names the memory it waited for

#### Scenario: a host that stays short of memory still converges {#deployment/FR-12292/S2}
- **GIVEN** a host that stays under the bound
- **WHEN** the longest wait is over
- **THEN** the play runs and the log says it goes on with too little free memory

### Requirement: `deployment/FR-12293` - the health probe lists the killed lanes

The probe of `lagrange-health-units` SHALL write, for each account, `lanes-ACCOUNT.txt` with one line for each `lane-NAME.service` whose last end of the last six hours was a failure and that is not active: the unit, the Unix time of that end and systemd's line about it. The steward's unit SHALL pass the directory of these files to the steward.

#### Scenario: a killed lane is listed and a running one is not {#deployment/FR-12293/S1}
- **GIVEN** two lanes the OOM killer ended, one of which runs again
- **WHEN** the probe runs
- **THEN** the file holds one line, for the lane that does not run, with the time and `Failed with result 'oom-kill'`

### Requirement: `deployment/FR-12294` - a lane has the OOM score of a loop run

The `loop_host` role SHALL give every `lane-NAME.service` of a loop account `OOMScoreAdjust=500`, the score of a loop run, by a drop-in the user manager applies to each unit of that name, whoever starts it.

#### Scenario: a lane unit takes the score of a loop run {#deployment/FR-12294/S1}
- **GIVEN** a loop account
- **WHEN** the role writes the account's slices
- **THEN** the drop-in of `lane-*.service` holds the score a loop run starts with, and the user manager reads it

### Requirement: `deployment/FR-12301` - a run is counted at the anonymous memory its gate used

The expected memory of a run of `lagrange-lane-gate REPO GATE`, wherever `deployment/FR-1586`, `deployment/FR-9174` and
`deployment/FR-9392` count its expected peak, SHALL come from the anonymous memory in the rows of
`LANE_GATE_LOGS/runs.tsv`, a row that holds none counting at its peak. It SHALL be the 95th percentile of the last 20
rows of the repository and gate; with no such row, the 95th
percentile of the last 40 of the repository and the gate's kind once ten are recorded; for a light gate then the 95th
percentile of the repository's last 40 light runs of any kind that ended by themselves, once ten are recorded, or that
of the rows its own kind has when it is more; else the fallback of
`deployment/FR-1586`. None of these percentiles SHALL be the single largest of three rows or more. The growth still due of an admitted run SHALL be its expected memory less the anonymous memory of
its unit, and less the unit's `MemoryCurrent` when the unit's memory statistics do not read. The memory reserve, the
memory floor and the pressure bounds SHALL stay as they are.

#### Scenario: page cache is not counted {#deployment/FR-12301/S1}
- **GIVEN** `MemAvailable` of 9000 MB, a reserve of 4096 MB, and five recorded `precommit` runs with a peak of 6200 MB and 3300 MB anonymous
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted; with the same rows holding `-` for the anonymous memory it exits 75 with `under the peak 6200 MB`

#### Scenario: one odd run does not hold the next ones off {#deployment/FR-12301/S2}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous, one of them 18369 MB
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted; with two runs of 18369 MB it exits 75 with `under the peak 18369 MB`; and both hold for the first run of a gate whose kind has 19 such rows under other gates

#### Scenario: an admitted run is owed its anonymous memory {#deployment/FR-12301/S3}
- **GIVEN** an admitted run expected at 6000 MB whose unit holds 5500 MB, 1000 MB of it anonymous, and `MemAvailable` of 12000 MB
- **WHEN** a `precommit` bundle whose gate used 3300 MB arrives
- **THEN** it exits 75 with `less 5000 MB still due to admitted runs`

#### Scenario: the first run of a kind counts as the repository's light runs {#deployment/FR-12301/S4}
- **GIVEN** `MemAvailable` of 9000 MB, no row of `precommit`, and ten whole light runs of 5200 MB beside a cut one of 5000 MB and a heavy step
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 5200 MB`; with nine such rows it says 6144 MB, a heavy gate says 8192 MB, and a run of the kind of the cut one says 6144 MB

### Requirement: `deployment/FR-12302` - a landing waits for the host before every lane check

The mix of a loop host (`deployment/FR-1676`) SHALL ask the first check host again with `--wait` for a run of class
`land` that no check host took, so the landing waits there as `coding-loop/FR-2229` says instead of asking anew. While
an attached landing waits for the host, every lane claim of any other repository of the account, but for one that `deployment/FR-12315` lets start, SHALL be refused with
`a landing of REPO waits for the host and goes first`, for at most `LANE_GATE_LAND_HOLD_S` seconds (default 1800) from
the start of that wait. A run that holds a seat SHALL go on.

#### Scenario: a lane of another repository lets the landing in {#deployment/FR-12302/S1}
- **GIVEN** a landing of `demo` that waits for the memory of the host
- **WHEN** a lane claim of `other`, the same account's, arrives
- **THEN** it exits 75 with `a landing of demo waits for the host and goes first`, and once the landing has ended a lane claim of `other` runs

#### Scenario: the hold ends {#deployment/FR-12302/S2}
- **GIVEN** the landing of S1 with `LANE_GATE_LAND_HOLD_S=0`
- **WHEN** a lane claim of `other` arrives
- **THEN** it runs

#### Scenario: a landing command asks to wait {#deployment/FR-12302/S3}
- **GIVEN** a loop host whose check host refuses the first claim
- **WHEN** `mix test` runs with `LAGRANGE_MIX_CLASS=land`, then with no class
- **THEN** the landing's second claim carries `--wait`, and no claim of the lane's does

### Requirement: `deployment/FR-12309` - the steward's git reads the mirror rewrites

Where the loop host role makes the steward's account, that account's git config SHALL include the rewrites file of the
rows' `git_insteadof` urls (`deployment/FR-302`), before the steward's checkout is compiled. With no url listed, no
include SHALL be added.

#### Scenario: the steward fetches from the mirror {#deployment/FR-12309/S1}
- **GIVEN** a row whose `git_insteadof` lists a url of another row's repository
- **WHEN** the host is converged
- **THEN** that url resolves to the mirror for the steward's account, a second converge changes nothing, and where the role makes no steward account its config is left as it was

### Requirement: `deployment/FR-12271` - the seat queue is read by one command from any account

`lagrange-lane-gate REPO queue [--json]` SHALL list each held seat of REPO and each waiting run in the order of admission, with its gate, class, tree and the seconds since it began, and for a waiting run the refusal of its last look and the resource that refused: `seats`, `memory`, `load`, `pressure`, `promise` (the run would fit without the growth still due to admitted runs) or `order` (a run that goes first). A mix gate SHALL be shown by its task without its arguments. An account with no settings for REPO SHALL read the values it needs from the owner's file without running it and without sudo. The command SHALL take no seat, write nothing and remove nothing.

#### Scenario: a held seat and two waiting runs {#deployment/FR-12271/S1}
- **GIVEN** the one seat is held, and an attached and a detached run wait
- **WHEN** `queue` runs, and `queue --json`
- **THEN** both name the holder with its gate and tree, and each waiting run with its place, its age and that every seat is busy

#### Scenario: the resource of each refusal {#deployment/FR-12271/S2}
- **GIVEN** runs refused for memory, load, pressure, a promise to admitted runs and a landing that goes first
- **WHEN** `queue --json` runs
- **THEN** each row names its own resource and the text of its refusal

#### Scenario: an account with no settings {#deployment/FR-12271/S3}
- **GIVEN** an account without settings for REPO, an owner's settings it can read, and queue entries of runs that are gone
- **WHEN** it runs `queue --json`
- **THEN** it gets the holders, no command of the settings file has run, and every file of the queue is as before
- **AND** with no settings to read the command exits 2 and says the host has no seats of REPO

### Requirement: `deployment/FR-12273` - the gate's rules and a commit without code are answered in the caller's tree

`lagrange-mix` SHALL run `gatehouse.openspec.gate_export` in the caller's own tree as `deployment/FR-9364` sets for a command that reads only the source tree. It SHALL run `gatehouse.openspec.task_commit` there too while every staged file is a Markdown file or a YAML file under `openspec/`, the repository's hooks choosing the steps. A commit with any other staged file SHALL go to a seat.

#### Scenario: the export of the gate's rules asks no seat {#deployment/FR-12273/S1}
- **GIVEN** every seat of the repository held and a build of the task in the caller's tree
- **WHEN** `gatehouse.openspec.gate_export` runs through the shim
- **THEN** it runs at once in the caller's tree and exits with the task's exit

#### Scenario: a commit of ticks asks no seat, a commit of code does {#deployment/FR-12273/S2}
- **GIVEN** the seats of S1, and a staged `tasks.md` and `.openspec.yaml`
- **WHEN** `gatehouse.openspec.task_commit` runs through the shim, and again with a staged `.ex` file beside them
- **THEN** the first runs at once in the caller's tree, and the second waits for a seat

### Requirement: `deployment/FR-12263` - a command the warm run starts runs beside it

A mix command that a run in the loop host's warm checkout starts in that
checkout SHALL run there at once, with no seat, no queue and no turn of its
own, while that run lives. Any other command SHALL take its usual route.

#### Scenario: a nested command {#deployment/FR-12263/S1}
- **GIVEN** a light gate that runs in the warm checkout because every seat is busy
- **WHEN** it starts another mix command there
- **THEN** the command runs in the warm checkout at the run's low priority and no seat is asked

#### Scenario: a command that is not nested {#deployment/FR-12263/S2}
- **WHEN** a command carries the mark of a live local run outside the warm checkout, or the mark of an ended one inside it
- **THEN** it asks the check host for a seat

### Requirement: `deployment/FR-2204` - a steward pass runs a prebuilt tree and takes no build lock

The converge SHALL compile the steward's checkout, when its HEAD or `mix.lock` moved, into a build directory named by that HEAD. The steward's, health and waste units SHALL run on the build directory of the checkout's HEAD without compiling or checking dependencies, and SHALL NOT take Mix's build lock. A unit whose build directory is missing SHALL not start, naming the directory.

#### Scenario: the units run the HEAD's build without compiling {#deployment/FR-2204/S1}
- **GIVEN** the rendered `loop_host` role for a host with the steward
- **WHEN** the steward, health and waste unit files are read
- **THEN** each sets the build path of the checkout's HEAD and starts its task without compiling or checking dependencies

#### Scenario: two passes at once do not wait on each other {#deployment/FR-2204/S2}
- **GIVEN** a checkout compiled into its HEAD's build directory and another process holding Mix's build lock of the checkout
- **WHEN** a steward pass starts as its unit starts it
- **THEN** the pass ends within its own run time and never waits on the lock

### Requirement: `deployment/FR-2205` - the steward's units run through `lagrange-as`

Every unit the `loop_host` role writes for the steward's account SHALL start its commands through `lagrange-as` with that account, so mise's state and cache are under the account's home.

#### Scenario: a steward unit's command goes through the helper {#deployment/FR-2205/S1}
- **GIVEN** the rendered `loop_host` role for a host with the steward
- **WHEN** the steward, health and waste unit files are read
- **THEN** every `ExecStart` and `ExecCondition` starts with the `lagrange-as` path and the steward's account

### Requirement: `deployment/FR-1529` - a forward to a check host carries main

When a fleet (`deployment/FR-478`) fills a repository row's `forward` with a host whose role is `:check`, the mirror's
forward to it SHALL push every head and tag, `refs/heads/main` included, whatever the mirror's `green` names; a check
host judges commits that are not proven yet. A forward the fleet fills with a `:loop` host, and a row's own `forward`
URL, SHALL keep the hold of `deployment/FR-443`.

#### Scenario: a fleet forward to a check host is not held {#deployment/FR-1529/S1}
- **GIVEN** a fleet with `dev` (loop) then `check` (check), both holding `lagrange`
- **WHEN** `dev`'s rows are derived and its mirror hook rendered
- **THEN** the `lagrange` row has `forward_hold: false` and the hook forwards to `check`'s mirror with hold 0

#### Scenario: a fleet forward to a loop host is held {#deployment/FR-1529/S2}
- **GIVEN** a fleet whose next host after the deriving host for `lagrange` is a loop host
- **WHEN** the rows are derived and the hook rendered
- **THEN** the `lagrange` row has `forward_hold: true` and the hook forwards with hold 1

#### Scenario: a row's own forward URL is held {#deployment/FR-1529/S3}
- **GIVEN** the fleet of S1 and a `lagrange` row that sets its own `forward`
- **WHEN** the rows are derived and the hook rendered
- **THEN** the row is unchanged, without `forward_hold`, and the hook forwards to its URL with hold 1

### Requirement: `deployment/FR-1609` - a repository row declares a pinned headless browser

A repository row MAY carry `headless_browser` with `source: chrome_for_testing`, `version`, `sha256` and `command` (default `chrome`). On a host serving the row, the role SHALL download the linux64 archive of that version, SHALL verify its sha256 before unpacking, SHALL unpack it into a directory named by the version and SHALL point `command` on the accounts' PATH at its `chrome` last. A hash mismatch SHALL fail the converge naming the expected and actual hashes, and SHALL leave the previously linked browser in place. A row without the key SHALL render no browser task.

#### Scenario: a pinned archive installs {#deployment/FR-1609/S1}
- **GIVEN** a row with a version and the sha256 of a fixture archive
- **WHEN** the role renders and runs against the fixture
- **THEN** the archive is unpacked under the versioned directory and `chrome` links to it

#### Scenario: a hash mismatch installs nothing {#deployment/FR-1609/S2}
- **GIVEN** a row whose sha256 differs from the archive
- **WHEN** the role runs
- **THEN** the converge fails naming both hashes and the earlier link is unchanged

#### Scenario: no key renders no task {#deployment/FR-1609/S3}
- **GIVEN** rows without `headless_browser`
- **WHEN** the role renders
- **THEN** no browser download task is rendered

### Requirement: `deployment/FR-1610` - the converge starts the declared browser as each account

The role SHALL load an AppArmor profile that lets the unpacked browser create a user namespace and nothing else, and SHALL start `command --headless --dump-dom about:blank` as each loop account after it. A failure SHALL be a `fail` row of `mix host.probe --loop` naming the missing library or the denied profile, and the converge SHALL name the probe as its next step.

#### Scenario: a working browser passes the probe {#deployment/FR-1610/S1}
- **GIVEN** a host with the browser installed and its profile loaded
- **WHEN** the probe runs
- **THEN** the browser row is `ok`

#### Scenario: a missing library is named {#deployment/FR-1610/S2}
- **GIVEN** a browser whose start exits 127 with `libnss3.so: cannot open shared object file`
- **WHEN** the probe runs
- **THEN** the row is `fail` and names `libnss3.so`

### Requirement: `deployment/FR-12303` - a whole gate starts on the loop host only with the memory it needs

The mix of a loop host SHALL start `precommit` and `gatehouse.run` on the host itself, in the warm checkout or in the caller's tree, only while `MemAvailable` is at least `LAGRANGE_MIX_GATE_FLOOR_KB`, by default 16777216 and never less than the floor of every command. Below it the run SHALL say the memory the host has and that floor, and wait for a seat or for the memory. A command a running local gate started SHALL not be held. The `loop_host` role SHALL write the figure from `lagrange_loop_mix_gate_floor_mb`.

#### Scenario: a precommit waits where a small command runs {#deployment/FR-12303/S1}
- **GIVEN** no check host that answers and `MemAvailable` of 12 GB
- **WHEN** `mix gatehouse.run precommit` and then `mix compile` run
- **THEN** the first exits 75 after its wait with `under the floor of 16384 MB` and never runs here, and the second runs here

#### Scenario: the precommit starts once the memory is there {#deployment/FR-12303/S2}
- **GIVEN** the host of S1 with `MemAvailable` of 16 GB
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** it runs here

#### Scenario: the inventory sets the floor {#deployment/FR-12303/S3}
- **GIVEN** the host of S1 with `LAGRANGE_MIX_GATE_FLOOR_KB=0`
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** it runs here at the floor of every command

### Requirement: `deployment/FR-12308` - a landing starts on the first check host with room

Where a loop host names more than one check host, a run of class `land` that none took SHALL ask each of them again at
every poll, the primary first, and never with `--wait`, in place of what `deployment/FR-12302` says of the first host.
The lane gate SHALL answer an attached landing that carries a ticket (`deployment/FR-12262`) and no `--wait` at once,
with exit 75 and its place, whether seats or the host refuse it. While such a ticket is renewed within
`LANE_GATE_TICKET_S`, it SHALL hold back the lane claims of its repository, and those of the account's other
repositories where the host refused it, as an attached landing that waits there does (`coding-loop/FR-2229`,
`deployment/FR-12302`) and with the exception of `deployment/FR-12315`, the latter for at most `LANE_GATE_LAND_HOLD_S` from the ticket's arrival. The time a claim
waits inside a check host SHALL count to `LAGRANGE_MIX_MAX_WAIT_S`, and a run with no check host SHALL wait for room
within the same bound.

#### Scenario: the first host has no free seat {#deployment/FR-12308/S1}
- **GIVEN** a landing whose first check host keeps its one seat busy, and a second host refusing for its load
- **WHEN** the load of the second host falls
- **THEN** the landing runs there while the first host's seat is still held; until then a lane claim on either host exits 75 with `a landing check waits for the next free seat and goes first`, and after it the landing's place on the first host is gone

#### Scenario: the first host is busy {#deployment/FR-12308/S2}
- **GIVEN** the landing of S1 with a free seat on the first host, whose load refuses it for good
- **WHEN** the load of the second host falls
- **THEN** the landing runs there, and the lane claims yield as in S1

#### Scenario: the hold on another repository is bounded {#deployment/FR-12308/S3}
- **GIVEN** a ticket of a landing of `demo` whose last refusal ends with `the host is busy`
- **WHEN** a lane claim of `other`, the same account's, arrives
- **THEN** it exits 75 with `a landing of demo waits for the host and goes first`; with a ticket not renewed for longer than `LANE_GATE_TICKET_S`, or one older than `LANE_GATE_LAND_HOLD_S`, it is not refused for that landing

#### Scenario: no check host and no room {#deployment/FR-12308/S4}
- **GIVEN** a loop host with no check host whose CPU is at its ceiling, and `LAGRANGE_MIX_MAX_WAIT_S=1`
- **WHEN** `mix test` runs
- **THEN** it says that it waits for room, and exits 75 with `waited N s for room here; stopped`

### Requirement: `deployment/FR-12312` - a seat run whose connection ended gives its verdict or none

The mix of a loop host (`deployment/FR-1676`) SHALL send each run over an ssh connection of its own (`ControlPath=none`)
with `ServerAliveInterval=15` and `ServerAliveCountMax=4`. When a seat took the run and ssh then ends with 255 and no
whole result, the mix SHALL ask the same host for the run with `--rejoin` and the run's ticket, again at every poll
while the host does not answer, for at most `LAGRANGE_MIX_REJOIN_S` (300) seconds, and SHALL use the output, the result
and the exit it gets as the run's. The lane gate SHALL answer `--rejoin` by joining the live run of that ticket, tree
and command, else with the result it kept, else with exit 75, and SHALL start nothing. It SHALL keep the result, the log
and the exit of a mix run with a ticket for at least ten minutes. When the host has no such run or does not answer, the
mix SHALL start the run again, once, from the tree it sent, on the first host that takes it; after a second loss it
SHALL say `no verdict` and exit 75, never 255. It SHALL apply one result at most.

#### Scenario: the run still goes on {#deployment/FR-12312/S1}
- **GIVEN** a command that takes a while on a seat and changes a file
- **WHEN** the connection ends after the seat's first line, also when the host does not answer the first question for the run
- **THEN** the mix joins the run, exits with its code and has the changed file here, and the command ran once

#### Scenario: the run ended meanwhile {#deployment/FR-12312/S2}
- **GIVEN** the command of S1
- **WHEN** the connection ends before the result came and the run ends on its seat
- **THEN** the mix gets the result the host kept, with its log and exit, and the command ran once

#### Scenario: the run is gone {#deployment/FR-12312/S3}
- **GIVEN** a run whose seat is gone with its connection
- **WHEN** the host answers that it has no such run, or does not answer within the bound
- **THEN** the mix says that the run starts again, once, and gives the verdict of that run

#### Scenario: the run is lost twice {#deployment/FR-12312/S4}
- **GIVEN** a run started again after a loss
- **WHEN** it is lost too
- **THEN** the mix says `no verdict`, exits 75 and changes nothing here

#### Scenario: the connection is the run's own {#deployment/FR-12312/S5}
- **WHEN** a command goes to a seat
- **THEN** its ssh names `ControlPath=none`, `ServerAliveInterval=15` and `ServerAliveCountMax=4`

### Requirement: `deployment/FR-12313` - a gc the scratch sweep could not start is missed, not failed

The scratch sweep (`deployment/FR-357`) SHALL start each checkout's `gc` with no wait for a check seat. A `gc` that found no
seat and no build of its dependencies SHALL be named in a notice-level line and SHALL NOT fail the sweep, until the
checkout's `gc` was missed for over 24 hours, counted from the first miss after its last run: from then on each miss SHALL
be a warning that names the checkout, and the sweep SHALL exit 1. Every other checkout's `gc` SHALL still run.

#### Scenario: a missed gc is a notice {#deployment/FR-12313/S1}
- **GIVEN** two Mix checkouts, the `gc` of one finding no seat and no build
- **WHEN** the sweep runs
- **THEN** it exits 0, names that checkout as skipped and runs `gc` in the other

#### Scenario: a gc missed for over a day fails the sweep {#deployment/FR-12313/S2}
- **GIVEN** a checkout whose `gc` was first missed 25 hours ago
- **WHEN** the sweep misses it again, then runs it, then misses it once more
- **THEN** the first sweep exits 1 naming the checkout, and the two later ones exit 0

### Requirement: `deployment/FR-12314` - a fault before a run has its seat is no verdict

An entry of `lagrange-lane-gate` for a gate that its own fault ends before it took or joined a seat SHALL exit 75, never 1, and SHALL say that nothing ran. The length of the queue SHALL end no entry. `lagrange-lane-run` SHALL take an exit 1 of a host that named no seat as a host that does not answer, so it asks again within its wait and never exits 1 for it.

#### Scenario: a long queue ends no entry {#deployment/FR-12314/S1}
- **GIVEN** a tree queued as R1, and 20 later runs whose gates together are longer than a pipe holds
- **WHEN** the tree is sent again
- **THEN** the call exits 0 with R1 and its place, and no broken pipe is reported

#### Scenario: a fault before the seat is a retry {#deployment/FR-12314/S2}
- **GIVEN** held seats and a queue directory that cannot be made
- **WHEN** a tree is sent with `--detach`
- **THEN** the call exits 75, says that nothing ran, and no gate ran

#### Scenario: the client takes an exit 1 without a seat for no answer {#deployment/FR-12314/S3}
- **GIVEN** a host that answers 1 and names no seat
- **WHEN** `lagrange-lane-run` runs without a wait, and with one while the host's second answer is 0
- **THEN** the first exits 255 and says that nothing ran, and the second asks again and exits 0

### Requirement: `deployment/FR-9391` - a memory overrun ends one run and not the account's other work

The `loop_host` role SHALL set `ManagedOOMMemoryPressure=auto` on the owner's `user@UID.service`, with or without a
watched row, and `ManagedOOMMemoryPressure=kill` with a limit of 60 % on `lagrange-runs.slice`, and SHALL reload the
system manager when the first changes. Each unit the watch starts in that slice SHALL carry `OOMScoreAdjust=500`. A
lane-gate seat run of class `land` or `main` SHALL carry `OOMScoreAdjust=400` and `ManagedOOMPreference=avoid`.

#### Scenario: systemd-oomd judges the run slice only {#deployment/FR-9391/S1}
- **GIVEN** a loop account, with watched rows and without
- **WHEN** the role writes the account's slices
- **THEN** `user@UID.service` is set to `auto`, `lagrange-runs.slice` to `kill` at 60 %, and the system manager reloads

#### Scenario: a landing outlasts a lane {#deployment/FR-9391/S2}
- **GIVEN** a converged lane gate
- **WHEN** a claim of class `land` runs
- **THEN** its unit carries `OOMScoreAdjust=400` and `ManagedOOMPreference=avoid`

#### Scenario: the kernel picks a watch's run by size {#deployment/FR-9391/S3}
- **GIVEN** a watch with a ready change
- **WHEN** it starts the run's unit
- **THEN** the unit is in `lagrange-runs.slice` with `OOMScoreAdjust=500`

### Requirement: `deployment/FR-9392` - the lane gate starts a run only with room in its slice

`lagrange-lane-gate` SHALL refuse a claim with exit 75, naming `lagrange-runs.slice`, its room and its limit, while the
least room under a numeric `memory.high` or `memory.max` of that slice and the groups above it, counting
`inactive_file` as free, less a reserve of a tenth of that limit up to `LANE_GATE_MEM_RESERVE_MB` and the growth still
due to admitted runs, is under the run's expected peak or half that limit, whichever is less. The growth still due
SHALL count the loops, answers and lanes in the slice by the rule of `testing/FR-12282`, and the seats' runs by their
recorded peaks. A heavy claim with `--wait` SHALL wait in the heavy queue instead. A slice that cannot be read SHALL admit.

#### Scenario: a full slice refuses {#deployment/FR-9392/S1}
- **GIVEN** 40000 MB of `memory.high` and an expected peak of 6144 MB
- **WHEN** a precommit arrives at 10143 MB of room, and again at 10144 MB
- **THEN** the first exits 75 naming the slice and starts nothing, and the second runs

#### Scenario: a heavy run waits for room {#deployment/FR-9392/S2}
- **GIVEN** a full slice
- **WHEN** a prepush arrives with `--wait`
- **THEN** it waits in the heavy queue and runs once the slice has room

#### Scenario: what the slice's units still owe is no room {#deployment/FR-9392/S3}
- **GIVEN** a slice with room for the peak, and a loop that just started and holds 100 MB
- **WHEN** a precommit arrives
- **THEN** it exits 75 naming 1436 MB still due to admitted runs

### Requirement: `deployment/FR-12315` - a lane run that fits beside a waiting landing starts

A landing that waits for memory SHALL keep its place and the memory it needs, and a lane run that fits beside that need
SHALL start. Where `coding-loop/FR-2229`, `deployment/FR-12302` or `deployment/FR-12308` would refuse a lane claim for
waiting landings, the claim SHALL go on to the other rules of admission while all of these hold:

- every such landing was last refused for the memory of `lagrange-runs.slice` or for `MemAvailable`;
- the expected memory of the claim and of those landings together is at most the free memory of the slice and of the
  host, less the reserve and the growth still due, and where the landings alone exceed that, with what the runs
  admitted before the oldest of those waits are counted at;
- the oldest of those waits is younger than the 95th percentile of the wall time of the last 40 runs of
  `LANE_GATE_LOGS/runs.tsv`; with fewer than ten such runs no claim goes on.

A free seat SHALL stay for each waiting landing of the claim's repository. The reserve, the pressure bounds, the cost
and the number of seats SHALL stay as they are.

#### Scenario: a small run starts, a larger one yields {#deployment/FR-12315/S1}
- **GIVEN** a landing of `demo` counted at 20000 MB that waits for memory, 20000 MB left, and an earlier run counted at 10000 MB
- **WHEN** lane claims counted at 2000 MB and at 6000 MB arrive, of `demo` and of `other`
- **THEN** the small ones are admitted; the larger ones exit 75 with the line of `coding-loop/FR-2229` and of `deployment/FR-12302`

#### Scenario: small runs never add up to the landing's memory {#deployment/FR-12315/S2}
- **GIVEN** the landing of S1 and lane runs of 2000 MB each admitted since it came
- **WHEN** one more claim of 2000 MB arrives
- **THEN** it is admitted beside one such run and refused beside two

#### Scenario: the landing's wait is bounded by a measured time {#deployment/FR-12315/S3}
- **GIVEN** recorded runs of 600 s each
- **WHEN** a small claim arrives after the landing waited 500 s, then 600 s, and then with six recorded runs
- **THEN** only the first is admitted

#### Scenario: a free seat stays for the landing {#deployment/FR-12315/S4}
- **GIVEN** three seats, one and then two of them held
- **WHEN** a small claim arrives
- **THEN** it is admitted with two seats free and refused with one

#### Scenario: a wait for anything else holds every lane run {#deployment/FR-12315/S5}
- **GIVEN** a landing that waits for the CPU pressure, for a seat, or with no refusal written yet
- **WHEN** a small claim arrives
- **THEN** it exits 75 with `a landing check waits for the next free seat and goes first`

#### Scenario: a real landing and a real small check {#deployment/FR-12315/S6}
- **GIVEN** `precommit --class=land --wait` that waits for memory, with a ticket and without one
- **WHEN** a small check arrives, and the memory comes free after it
- **THEN** the small check ends with exit 0 while the landing waits, and then the landing runs
