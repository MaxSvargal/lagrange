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

`Axonn.Hosting.DataStore.harden_platform_database/0` revokes `CONNECT` on the
platform database from `PUBLIC`. The deployment MUST invoke it, and MUST then
consult `platform_database_hardened?/0` and refuse to report a completed
deployment while that answers false.

The read-back is the requirement, not a convenience. `DataStore`'s moduledoc
records how the gap was found — by running the SQL, not by reviewing it — and
what made it invisible: PostgreSQL grants `CONNECT` on every database to
`PUBLIC`, the platform database was created by `mix ecto.create`, and **the
cross-sandbox half of the guarantee passed the whole time**. The scenario everyone pictures worked, so a
deployment that applied the mutation and moved on would look identical whether
the revoke took or not.

A verifier that exists and is never consulted is the same defect one step later.

#### Scenario: a completed deployment has a hardened platform database {#deployment/FR-002/S1}

- **WHEN** the release's database setup entry point has run to completion
- **THEN** `platform_database_hardened?/0` answers true
- **AND** a sandbox credential issued by `Axonn.Hosting.DataStore` is refused a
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

Evidence: [2026-09-21-migrate-from-a-release-not-a-mix-task](../../changes/archive/2026-09-21-migrate-from-a-release-not-a-mix-task/specs/deployment/spec.md).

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
in it and then prints that password.

Evidence: [2026-09-21-migrate-from-a-release-not-a-mix-task](../../changes/archive/2026-09-21-migrate-from-a-release-not-a-mix-task/specs/deployment/spec.md).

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

### Requirement: `deployment/FR-006` — the host's capabilities are read from the running kernel, never assumed by the installer

Provisioning MUST verify each kernel facility it arranged by probing for it
afterwards, and MUST refuse to report a provisioned host when a probe fails.
Re-running MUST change nothing.

The facilities are cgroup v2 delegation, unprivileged user namespaces, and a
lingering session for `systemd-run --user`. `ExSandbox.Mechanism.Beam` asks the
kernel for all three and refuses to run rather than confining partially — which
means a half-provisioned host produces a platform that starts, serves Studio,
accepts a build, and refuses every sandbox. The installer is the only component
positioned to catch that, because it is the only one that knows what it just
tried to do.

Evidence: [2026-10-23-run-ci-through-the-gates](../../changes/archive/2026-10-23-run-ci-through-the-gates/specs/deployment/spec.md).

#### Scenario: a host that cannot confine is not a provisioned host {#deployment/FR-006/S1}

- **WHEN** provisioning completes on a host where any of cgroup v2 delegation,
  unprivileged user namespaces, or the lingering user session is unavailable
- **THEN** it reports failure naming the facility
- **AND** it MUST NOT leave the platform's serving unit enabled

#### Scenario: provisioning twice leaves the same host {#deployment/FR-006/S2}

- **WHEN** the provisioning run is executed a second time against a host it
  already provisioned
- **THEN** it makes no change and reports success

### Requirement: `deployment/FR-007` — what differs between the build and the run is resolved at run time

No credential and no host-dependent setting may be compiled into a release.
Anything whose correct value depends on *where the artifact runs* MUST be read
in `config/runtime.exs`, and a required one MUST make the node refuse to boot
when absent rather than fall back to a default.

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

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

### Requirement: `deployment/FR-008` — a sandbox reaches its database without a network path to the host

A sandbox MUST be able to connect to its own database, and MUST NOT acquire a
network route to any address belonging to the host in order to do it. On a
single-box deployment the connection is a unix socket bind-mounted into the
sandbox.

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

The socket is also the seam the architecture already names.
`Axonn.Hosting.DataStore`'s moduledoc records that the sandbox database server
"is a separate server in the deployment model, and it is only *coincidentally*
the same host today." When the tenant cluster moves to its own host, the
coincidence ends and pgbouncer becomes an ordinary allowlist entry — with no
change to `HostAliases` needed, because none was made.

#### Scenario: a sandbox reads and writes its own database {#deployment/FR-008/S1}

- **WHEN** tenant code in a provisioned sandbox connects to its database and
  writes a row
- **THEN** the write succeeds

#### Scenario: no host address became reachable to make that work {#deployment/FR-008/S2}

- **WHEN** tenant code in that same sandbox attempts a TCP connection to any
  address `HostAliases` reports for this host, on the database port or any other
- **THEN** the attempt is refused
- **AND** the refusal names `:host_alias`

---

### Requirement: `deployment/FR-009` — a sandbox reaches the internet, and only through the allowlist

Tenant code MUST be able to reach external services, and every egress decision
MUST be made by `ExSandbox.Egress.Policy` against a per-sandbox identity. A
lookup that finds no entry MUST deny.

The identity is the source /30 of the sandbox's network namespace, read with
`:inet.peername/1`. `Policy`'s own documentation states what that buys: "there
is no token to steal, no header to spoof, and no name to collide with." The
requirement here is only that the deployment does not undo it — by granting a
default route, by running the relay outside the namespace, or by configuring a
fallback that makes a miss into a permit.

#### Scenario: an allowed destination is reachable {#deployment/FR-009/S1}

- **WHEN** tenant code in a sandbox requests a destination on that sandbox's
  allowlist
- **THEN** the request completes

#### Scenario: a lookup miss denies {#deployment/FR-009/S2}

- **WHEN** tenant code requests a destination with no entry for its /30
- **THEN** the request is refused
- **AND** no default route carried it out of the namespace

---

### Requirement: `deployment/FR-010` — the edge does not start before the gate can answer

Caddy MUST NOT accept connections until the endpoint its `ask` directive queries
is answering. The ordering MUST be enforced by the service manager, not by the
order an operator types commands. Stopping, starting or restarting a platform
release during a deploy MUST NOT stop or restart the edge.

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

The gate is `AxonnWeb.InternalEndpoint`, bound to a loopback address by
`config/config.exs`, with `AxonnWeb.InternalEndpoint.Guard` refusing to boot on
a routable address. The bind is the whole of its protection: Caddy has no
credential to present mid-handshake.

#### Scenario: a restart cannot reorder them {#deployment/FR-010/S1}

- **WHEN** the host is rebooted
- **THEN** the platform's serving unit is answering the ask endpoint before the
  edge accepts its first connection

#### Scenario: a platform that will not start does not produce a silent edge {#deployment/FR-010/S2}

- **WHEN** the platform's serving unit fails to start
- **THEN** the edge does not serve on `:443` with an unanswerable gate

#### Scenario: a deploy leaves the edge running {#deployment/FR-010/S3}

- **WHEN** a deploy starts the new release and stops the old one
- **THEN** the edge's process and its runtime routes are the same before and after

---

### Requirement: `deployment/FR-011` — the edge's configuration API is reachable only from the host's filesystem

Caddy's admin API MUST be bound to a unix socket with restricted ownership, and
MUST NOT be bound to any TCP address.

The admin API is a full configuration-rewrite capability: whatever can reach it
can add a route, change an upstream, or issue a certificate for a name it does
not control. `ops/caddy/Caddyfile:29` already declares
`admin unix//run/caddy-admin/admin.sock` and
`docs/explanation/kernel-boundaries.md` argues why. What this requirement adds
is that the deployment does not undo it — a TCP bind on this host is reachable
from tenant code, and that is a cross-tenant compromise path rather than a
hardening preference.

#### Scenario: no TCP listener carries the admin API {#deployment/FR-011/S1}

- **WHEN** the host's listening sockets are enumerated
- **THEN** no TCP socket serves the Caddy admin API

#### Scenario: tenant code cannot reach it {#deployment/FR-011/S2}

- **WHEN** tenant code in a sandbox attempts to reach the admin API by any route
- **THEN** the attempt fails

---

### Requirement: `deployment/FR-012` — after the cutover, every listener on the host is accounted for

When the cutover completes, the host MUST serve `:80` and `:443` from Caddy and
from nothing else, nginx MUST be stopped and removed rather than merely
disabled, and every remaining listening socket MUST be one this deployment
placed.

A disabled-but-installed nginx is
a package that returns on the next `apt` operation that pulls it in, competing
for a port that Caddy holds only while it is running.

#### Scenario: every listening socket is accounted for {#deployment/FR-012/S1}

- **WHEN** the host's listening sockets are enumerated after provisioning
- **THEN** `:80` and `:443` are held by Caddy
- **AND** every other listening socket is one this deployment placed, named
  with the unit that holds it
- **AND** no web server package other than Caddy is installed

#### Scenario: `axonn.io` serves the platform over TLS it issued {#deployment/FR-012/S2}

- **WHEN** `https://axonn.io/` is requested from outside the host
- **THEN** the platform responds
- **AND** the certificate was issued through the on-demand path, not installed
  by hand

---

### Requirement: `deployment/FR-013` — administrative access is by key, and the account that administers is not the account that serves

The host MUST refuse password authentication and MUST refuse direct `root`
login over SSH. Administration happens as a named account with `sudo`; the
platform, the databases and the edge each run as their own unprivileged system
account with no login shell.

⚠️ **Order is the whole risk in this requirement.** Disabling `PermitRootLogin`
before a second key-bearing account with working `sudo` exists locks the
operator out of a host with no console. Provisioning MUST verify the
replacement path works — as a real authentication, not as a line in a config
file — before it removes the old one, and MUST leave root login enabled if that
verification fails.

Password authentication is refused rather than merely discouraged because this
host publishes a service on the public internet and will be scanned within
minutes of the reinstall. A key-only host makes the guessing attack a
non-event, which is also why no log-scanning ban daemon appears in this change:
it would be parsing logs of failures that cannot succeed.

#### Scenario: a password is not a way in {#deployment/FR-013/S1}

- **WHEN** an SSH connection offers password authentication for any account
- **THEN** the server refuses it
- **AND** `root` is refused even with a correct key, unless the change window
  explicitly re-enabled it

#### Scenario: the serving accounts cannot be logged into {#deployment/FR-013/S2}

- **WHEN** the accounts running the platform, the databases and the edge are
  inspected
- **THEN** none has a login shell, a password hash, or an authorized key
- **AND** none is a member of a group granting `sudo`

---

### Requirement: `deployment/FR-014` — the inbound surface is default-deny, and the egress path is proven after the firewall exists

Every inbound packet to the host MUST be dropped unless it matches a named
rule, and the named rules MUST be exactly SSH, `:80` and `:443`. The firewall
MUST be in place *before* the egress graders run, and those graders' passing
after it is the evidence that it did not break confinement.

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

#### Scenario: nothing unnamed is reachable {#deployment/FR-014/S1}

- **WHEN** the host is port-scanned from outside
- **THEN** only SSH, `:80` and `:443` answer
- **AND** the ruleset's input policy is `drop`

#### Scenario: the firewall did not close the sandbox's way out {#deployment/FR-014/S2}

- **WHEN** `FR-009`'s scenarios are run against the host with the firewall
  loaded
- **THEN** an allowed destination is still reachable from a sandbox
- **AND** a lookup miss is still denied

---

### Requirement: `deployment/FR-015` — hardening MUST NOT disable the facilities confinement is built from

The host MUST keep an active LSM, a loaded seccomp filter, `pasta` on `PATH`
and `/dev/net/tun` present, and MUST permit the unprivileged user namespace
`bwrap --unshare-user` requires. The evidence is the sentence
`ExSandbox.Hardening.tier/0` produces, which is recorded into each sandbox's
own state.

Evidence: [2026-10-23-run-ci-through-the-gates](../../changes/archive/2026-10-23-run-ci-through-the-gates/specs/deployment/spec.md).

#### Scenario: the tier a sandbox records names real enforcement {#deployment/FR-015/S1}

- **WHEN** a sandbox is launched on the provisioned host and its recorded state
  is read
- **THEN** the tier string names an active LSM, a seccomp mode other than `0`,
  and the network layer as enforceable

#### Scenario: the namespace permission is not host-wide {#deployment/FR-015/S2}

- **WHEN** an unprivileged process that is not `bwrap` attempts to create a
  user namespace
- **THEN** the attempt is refused
- **AND** `bwrap --unshare-user` still succeeds

### Requirement: `deployment/FR-016` — a secret reaches a process without passing through a file anything else can read

Credentials MUST be delivered to the platform, the edge and the databases as
systemd credentials or as files owned by the consuming account with mode `0600`,
and MUST NOT appear in a unit file, in a world-readable `EnvironmentFile`, in
a command line, or in the repository.

The sandbox side of this is already solved and is not restated here:
`ExSandbox.Hardening.Linux` launches tenant processes under `env -i` with an
allowlist, and refuses a `granted_env` carrying any of `SECRET`, `PASSWORD`,
`DATABASE_URL`, `API_KEY`, `TOKEN`, `CREDENTIAL`, `PRIVATE_KEY`,
`RELEASE_COOKIE` or `ERLANG_COOKIE` as a substring. What this requirement
covers is the other half — how the value reaches the platform in the first
place — where nothing in the codebase is positioned to enforce anything.

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

#### Scenario: no secret is readable by an account that does not need it {#deployment/FR-016/S1}

- **WHEN** every file the provisioning run placed is enumerated with its mode
  and owner
- **THEN** no file containing a credential is readable by any account other than
  the one whose process consumes it

#### Scenario: the release's cookie is not a constant {#deployment/FR-016/S2}

- **WHEN** the running node's distribution cookie is compared with the one in
  the built artifact's `releases/COOKIE`
- **THEN** the running value came from the host, not from the build

---

### Requirement: `deployment/FR-017` — memory pressure kills the build or the sandbox, never the platform

The host MUST have swap, and the kernel's out-of-memory killer MUST be biased
so that the platform's serving unit is the last thing on the host to be killed.
A sandbox exceeding its cgroup limit MUST be killed by that limit rather than
by global pressure.

The platform's serving unit and the platform database MUST each hold a
memory floor that the kernel does not reclaim while other units have memory
to give, and all sandboxes together MUST be held under one cap below what is
left. The floors and caps MUST be derived from the host's measured memory in
one place, and provisioning MUST refuse a budget whose floors exceed the
host. No sandbox process MUST start with the platform's out-of-memory
protection: a sandbox's score MUST be above every platform unit's, read back
from a running sandbox. Sustained memory pressure MUST be acted on by
killing within the sandbox or build slices before the host is exhausted.
A sandbox nearing its own cap MUST be throttled and reclaimed before it is
killed, and its pages unused for a while MUST be allowed into a bounded,
compressed swap. Under pressure inside the sandbox slice, an always-running
environment's sandbox MUST be reclaimed after on-demand ones. The sandbox
slice's share MUST be derived in the same budget, and provisioning MUST NOT
lower a running slice's limits below what its sandboxes use.

Evidence: .

#### Scenario: the platform outlives the thing that exhausted memory {#deployment/FR-017/S1}

- **WHEN** a process outside the platform's unit allocates until the host is out
  of memory
- **THEN** that process is killed
- **AND** the platform's serving unit is still answering afterwards

#### Scenario: a sandbox hits its own limit first {#deployment/FR-017/S2}

- **WHEN** tenant code in a sandbox allocates beyond the sandbox's memory limit
- **THEN** it is killed by the cgroup limit
- **AND** no other process on the host is killed

#### Scenario: many sandboxes within their limits cannot starve the platform {#deployment/FR-017/S3}

- **GIVEN** enough sandboxes that each stays under its own limit while together they exceed the sandbox cap
- **WHEN** they allocate at the same time
- **THEN** sandboxes are killed or throttled within the sandbox slice
- **AND** the platform's serving unit keeps answering and its database loses no backend

#### Scenario: a sandbox does not inherit the platform's protection {#deployment/FR-017/S4}

- **WHEN** provisioning reads the out-of-memory score of a process inside a running sandbox
- **THEN** it is higher than the score of the platform's serving unit and of the platform database
- **AND** provisioning reports failure naming the sandbox when it is not

#### Scenario: a budget that does not fit is refused {#deployment/FR-017/S5}

- **WHEN** provisioning runs on a host whose measured memory is smaller than the sum of the floors
- **THEN** it reports failure naming the floors and the host's memory, and changes no unit

#### Scenario: a sandbox nearing its cap slows before it is killed {#deployment/FR-017/S6}

- **WHEN** tenant code in a sandbox allocates past the sandbox's soft limit and stays under its cap
- **THEN** the sandbox is throttled and keeps running
- **AND** its scope reports `memory.events` `high` above zero and `oom_kill` at zero

#### Scenario: an on-demand sandbox gives memory back first {#deployment/FR-017/S7}

- **GIVEN** an always-running and an on-demand sandbox in a slice at its soft limit
- **WHEN** the kernel reclaims within the slice
- **THEN** the on-demand sandbox loses resident memory before the always-running one drops below its floor

#### Scenario: provisioning does not shrink a slice in use {#deployment/FR-017/S8}

- **GIVEN** a sandbox slice using more memory than the budget's computed soft limit
- **WHEN** provisioning runs in `--check`
- **THEN** it reports failure naming the slice's use and the computed limit, and changes no unit

### Requirement: `deployment/FR-018` — security updates install themselves; restarts stay deliberate

The host MUST apply security updates unattended, and MUST NOT reboot or restart
the platform's serving unit as part of doing so. A pending restart MUST be
visible to an operator rather than silent.

An unpatched
internet-facing host running tenant code is the larger risk, so the updates are
not optional; an automatic restart of the platform mid-session is an outage
nobody scheduled, and an automatic reboot re-runs `FR-010`'s ordering at a time
nobody chose.

#### Scenario: a security update lands without being asked {#deployment/FR-018/S1}

- **WHEN** a security update is published for a package on the host
- **THEN** it installs within a day
- **AND** neither the host nor the platform's serving unit restarted

#### Scenario: the operator can see what is waiting {#deployment/FR-018/S2}

- **WHEN** an update has installed a package requiring a restart to take effect
- **THEN** the host reports which services are running against deleted
  binaries, and the reboot flag is readable

---

### Requirement: `deployment/FR-019` — the host's logs survive a reboot and cannot fill its disk

The journal MUST be persistent and MUST be capped, and tenant-writable storage
MUST NOT be able to consume the space the databases and the journal need.

A host whose logs vanish on reboot cannot answer the one question asked after
an unexplained restart. A host whose logs fill the disk causes the restart. The
same is true of tenant scratch space, which is written by code this deployment
does not control — and which by construction will eventually write until it is
stopped.

#### Scenario: yesterday's logs are still there {#deployment/FR-019/S1}

- **WHEN** the host is rebooted and the journal is queried for the boot before
- **THEN** the entries are returned

#### Scenario: a runaway writer cannot take the host down {#deployment/FR-019/S2}

- **WHEN** tenant code writes until its storage is exhausted
- **THEN** its writes fail
- **AND** the platform's and the databases' filesystems still have space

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

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](../../changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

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

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](../../changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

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

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](../../changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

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

Evidence: [2026-10-20-build-the-platform-on-the-box-it-runs-on](../../changes/archive/2026-10-20-build-the-platform-on-the-box-it-runs-on/specs/deployment/spec.md).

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
probe the running system (`deployment/FR-002`, `deployment/FR-006`). A check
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

### Requirement: `deployment/FR-073` — production stops idle sandboxes

The production environment SHALL enable the idle sweep (`sandbox/FR-274`),
and provisioning SHALL report failure naming the switch when a converged
production environment leaves it off.

#### Scenario: a provisioned production host runs the idle sweep {#deployment/FR-073/S1}
- **WHEN** provisioning renders the production environment
- **THEN** it sets the idle sweep's switch on
