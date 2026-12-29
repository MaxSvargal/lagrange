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
refused unless the migration is marked as a contraction. Setup SHALL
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

### Requirement: `deployment/FR-091` — the sandbox gateway has its own lifecycle

Each sandbox host SHALL run its sandbox gateway as a unit separate from
the platform release units. A platform deploy SHALL NOT restart the
gateway. A gateway upgrade SHALL be a separate operator step. The deploy
SHALL report that step when it is due, and the step SHALL report how many
sandboxes it relaunched. The gateway SHALL hold no platform secret, cookie
or database credential, and no capability in the host's initial user
namespace. The upgrade SHALL NOT switch the platform to a gateway that
cannot launch a confined sandbox; the platform SHALL keep launching
sandboxes itself and the deploy SHALL record why.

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

`mix host.deploy` SHALL report the cutover apart from the checks after it. A failed cutover SHALL exit 1. A good cutover whose later check failed SHALL exit 3, name the failing check and tell the operator not to deploy again, because a second deploy moves `previous` off the release a rollback needs. Neither SHALL exit 0.

#### Scenario: the cutover fails {#deployment/FR-200/S1}
- **WHEN** `deploy.sh` exits non-zero
- **THEN** the task prints `fail cutover`, raises saying the cutover failed, and exits 1

#### Scenario: a later check fails {#deployment/FR-200/S2}
- **WHEN** `deploy.sh` exits 0 and a status item fails
- **THEN** the task prints `ok cutover` and a warning not to run `mix host.deploy` again, exits 3, and no item's next command is `mix host.deploy`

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

The `loop_host` play SHALL write `PREPUSH_HEAVY_RUNS` to an account's `~/.config/lagrange/prepush.env` from `lagrange_loop_heavy_runs` (default 2), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_HEAVY_RUNS` set to that value, or to 1 when the file holds none (`testing/FR-935`). The play SHALL write `PREPUSH_KEEP_GOING` from `lagrange_loop_keep_going` (default 1), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_KEEP_GOING` set to that value, or to 1 when the file holds none, so a failed lane does not hide the lanes after it (`testing/FR-1073`).

#### Scenario: the unit carries the heavy count {#deployment/FR-257/S1}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit
- **THEN** the settings hold `PREPUSH_HEAVY_RUNS=2` and the unit's `mix prepush` runs with `GATEHOUSE_HEAVY_RUNS=2`

#### Scenario: the unit keeps going after a failure {#deployment/FR-257/S2}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit
- **THEN** the settings hold `PREPUSH_KEEP_GOING=1` and the unit's `mix prepush` runs with `GATEHOUSE_KEEP_GOING=1`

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

### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole each night

`lagrange-prepush BRANCH SHA SINCE` SHALL run `mix prepush --since SINCE` in
the seat's clone, and without SINCE `mix prepush` as before. `lagrange-green`
(`deployment/FR-258`, `deployment/FR-262`) SHALL pass the current `green`
as SINCE when `green` exists, is an ancestor of the tip it proves, and the
last whole proof recorded in `lagrange-green-full` in the mirror did not
fail. Otherwise, and when `lagrange-green-full-request` exists in the
mirror, it SHALL prove the tip whole. A whole proof asked by that request
SHALL run even when `green` already covers the tip, SHALL consume the
request, and SHALL be skipped when `lagrange-green-full` or
`lagrange-green-failed` already names the tip. Each whole proof SHALL write
`<sha><TAB>passed` or `<sha><TAB>failed <log path>` to
`lagrange-green-full`; a failed one SHALL also write `lagrange-green-failed`
and leave `green`, as a failed proof does under `deployment/FR-258`. The
loop_host play SHALL install for the prepush account a `systemd --user`
`lagrange-green-full.timer`, enabled, on `lagrange_loop_green_full_schedule`
(default `*-*-* 03:00:00`, `Persistent=true`), whose oneshot service writes
the request, and SHALL add a second `PathChanged` on the request to
`lagrange-green.path`; `lagrange-green.service` SHALL run `lagrange-green`
once more when the request exists after its push-request loop. A second
converge SHALL change nothing.

#### Scenario: a tip green is an ancestor of is proved since green {#deployment/FR-295/S1}
- **GIVEN** a mirror whose `green` is the parent of the tip of `main`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip> <green>`, moves `green` to the tip on a pass, and writes no `lagrange-green-full`; and `lagrange-prepush develop <sha> <since>` runs `mix prepush --since <since>`

#### Scenario: without green the tip is proved whole {#deployment/FR-295/S2}
- **GIVEN** a mirror with no `green`
- **WHEN** `lagrange-green` runs
- **THEN** it starts `lagrange-prepush main <tip>` with no SINCE, writes `<tip><TAB>passed` to `lagrange-green-full`, and moves `green` to the tip

#### Scenario: the nightly request proves a covered tip whole {#deployment/FR-295/S3}
- **GIVEN** a converged loop host, a mirror whose `green` is the tip, and `lagrange-green-full-request` written by the timer's service
- **WHEN** `lagrange-green.service` runs
- **THEN** `lagrange-green` runs once, proves the tip whole, writes `lagrange-green-full`, and removes the request; with `lagrange-green-full` already naming the tip it proves nothing and removes the request; the converge writes and enables the timer, watches the request in the path unit, and a second converge changes nothing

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

### Requirement: `deployment/FR-294` - a prepush proof runs ahead of the loop's work, and both have a memory ceiling

For every loop owner, the loop_host play SHALL write the `systemd --user` unit `prepush.slice` with `CPUWeight=1000` and `IOWeight=1000`, and the drop-in `app.slice.d/10-lagrange.conf` with `CPUWeight=100` and `IOWeight=100`, so a prepush proof gets ten shares of a contested CPU for every one the loop's units and attended `systemd-run --user` runs get. The proof slice's name SHALL hold no `-`, so it sits beside `app.slice` and not under it. Both files SHALL carry `MemoryHigh` and `MemoryMax` from the role's defaults: the proof slice's fits the most test lanes the gate's budget runs on the host, and `app.slice`'s leaves room for the system and a proof when a process in it runs away. When either file changes, the play SHALL reload the owner's user manager. `lagrange-prepush` SHALL start its unit in `prepush.slice`. A second converge SHALL change nothing.

#### Scenario: the converge weighs the proof ten to one over the loop's work {#deployment/FR-294/S1}
- **GIVEN** a repository row marked `prepush: true` that the owner works in
- **WHEN** the loop play converges, and then converges again
- **THEN** the owner's `prepush.slice` holds `CPUWeight=1000` and `IOWeight=1000`, `app.slice.d/10-lagrange.conf` holds `CPUWeight=100` and `IOWeight=100`, the proof slice's name holds no `-`, and the second converge reports no change

#### Scenario: a prepush unit starts in the proof slice {#deployment/FR-294/S2}
- **GIVEN** the converged account
- **WHEN** `lagrange-prepush` starts a proof of a branch
- **THEN** it calls `systemd-run --user` with the unit `lagrange-prepush-<short>` and `--slice=prepush.slice`

#### Scenario: both slices carry a memory ceiling {#deployment/FR-294/S3}
- **GIVEN** the role's memory defaults, and separately an owner with no repository marked `prepush: true`
- **WHEN** the loop play converges
- **THEN** `prepush.slice` holds the proof's `MemoryHigh` and `MemoryMax`, `app.slice.d/10-lagrange.conf` holds the loop's `MemoryHigh` and `MemoryMax`, and the owner without a prepush repository still gets the drop-in with the loop's ceiling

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

When `lagrange_loop_self_converge` names a mirror row, the post-receive hook of that mirror SHALL write the sha a push moved `main` to into the request directory, which only the loop owner may write, and SHALL write nothing for a pusher who may not. A root oneshot unit SHALL take the newest request and SHALL refuse a sha the mirror's `main` does not hold, one that does not descend from the commit the host was last converged to, and a request that is no hex sha. When neither `packages/*/priv/ansible` nor `services.env` differs between the two commits, it SHALL move only the `commit` line of the host's source record. Otherwise it SHALL run the play an operator's converge left on the host, with the roles of the landed commit and the tags `base` and `loop_host`. Each accepted or refused sha SHALL end in one `converge` verdict row. A refusal or a failed play SHALL be red and SHALL fail the unit, and the converged commit SHALL stay as it was. A request written during a run SHALL cost one more run, at the newest sha.

#### Scenario: a landed role runs the kept play with the roles of that commit {#deployment/FR-12260/S1}
- **GIVEN** a host converged to the first commit of its mirror's main, and a landed commit that changes a role file
- **WHEN** the unit takes the request
- **THEN** the play runs once in the kept directory with that commit's roles, the row is green, the converged commit is the landed one, and nothing else of the commit is on the host

#### Scenario: a landing that changes no role moves the source record alone {#deployment/FR-12260/S2}
- **GIVEN** the same host and a landed commit that changes only `lib/`
- **WHEN** the unit takes the request
- **THEN** no play runs, the `commit` line of the source record names the landed commit, and the row is green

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
