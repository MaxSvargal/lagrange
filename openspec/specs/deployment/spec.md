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

`Axonn.Hosting.DataStore.harden_platform_database/0` revokes `CONNECT` on the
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

⚠️ **A configuration file saying a facility is enabled is not a probe.** CI
already carries the shape of this bug: `.github/workflows/ci.yml` runs
`sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0` because the
runner image sets it the other way, and a `sysctl.d` drop-in that is written but
never reloaded produces a file that reads correct and a kernel that is not.

#### Scenario: a host that cannot confine is not a provisioned host {#deployment/FR-006/S1}

- **WHEN** provisioning completes on a host where any of cgroup v2 delegation,
  unprivileged user namespaces, or the lingering user session is unavailable
- **THEN** it reports failure naming the facility
- **AND** it MUST NOT leave the platform's serving unit enabled

#### Scenario: provisioning twice leaves the same host {#deployment/FR-006/S2}

- **WHEN** the provisioning run is executed a second time against a host it
  already provisioned
- **THEN** it makes no change and reports success

---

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

⚠️ The second is the one that hides. An unset mechanism registry is `%{}`, and
a platform with an empty registry refuses every sandbox — which is
`ex_sandbox`'s designed behaviour, correct on a host that genuinely cannot
confine, and indistinguishable from a host that can. A node built in the wrong
shell is inert in a way that reads as a kernel problem.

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

⚠️ **The allowlist is not an option here, and this is the reasoning rather than
a preference.** `ExSandbox.Egress.HostAliases` discovers, from the running
kernel, every address that *is* this host, and classifies a match as
`:host_alias` — which beats `:rfc1918_private` precisely so that "it is a
private address" cannot be the argument for reaching it. pgbouncer co-located on
this box is therefore refused by construction, and the only way to allowlist it
is to widen `HostAliases` — removing the check that stops a sandbox dialing the
platform's own listeners in order to let it dial one of them.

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
order an operator types commands.

⚠️ **The failure has no error page.** On-demand TLS asks before it issues, and a
gate that does not answer means Caddy refuses the hostname *during the TLS
handshake* — so a visitor gets a failed connection with no HTTP response at all,
and an operator watching for a 502 sees nothing. `ops/caddy/Caddyfile` records
this at the `ask` directive; this requirement is what makes the record
operational.

The gate is `AxonnWeb.InternalEndpoint`, bound to `127.0.0.1:4001` by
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

nginx is currently answering on both ports with HTTP 502, so "the site is up" is
already true and already worthless as a check. A disabled-but-installed nginx is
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

⚠️ **This is the ordering that catches the defect, and it is easy to get
backwards.** `FR-009`'s graders passing on an unfirewalled host say nothing
about the host that will exist tomorrow. Sandbox egress is a userspace path —
`pasta` attaches the namespace, the redirect is installed *inside* the
sandbox's own netns with `nsenter -t <holder> -n nft`, and the relay accepts on
the host — so a host ruleset and a sandbox ruleset are separate namespaces and
a host `flush ruleset` does not touch a running sandbox. That separation makes
the firewall *probably* harmless, which is precisely the kind of claim that has
to be measured instead of reasoned about.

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

⚠️ **The obvious hardening move and the required one point in opposite
directions, and both are one sysctl.** Ubuntu 24.04 ships
`kernel.apparmor_restrict_unprivileged_userns=1`, which blocks
`bwrap --unshare-user`; `.github/workflows/ci.yml` works around it by setting
it to `0` on every run, MEASURED as 93 failed tests without it. Setting it to
`0` host-wide lifts the restriction for every binary on the machine — including
anything tenant code manages to execute. The narrow form is an AppArmor profile
granting `userns create` to `bwrap` alone, keeping the restriction on for
everything else. ⚠️ Disabling AppArmor entirely is the other direction of the
same mistake: it makes `bwrap` work *and* makes `tier/0` report `no LSM`, so
every sandbox launched afterwards records that this host enforces less than it
does — or rather, records the truth, which is the problem.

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

---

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

⚠️ A command line is not private. An inline `VAR=value cmd` lands in `sh`'s
argv, which is world-readable through `/proc`; this is how an operator's OAuth
token once reached a transcript, and the same mechanism applies to a database
password typed into a provisioning run.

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

Evidence: [2026-10-08-stand-up-the-production-host](../../changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

#### Scenario: the platform outlives the thing that exhausted memory {#deployment/FR-017/S1}

- **WHEN** a process outside the platform's unit allocates until the host is out
  of memory
- **THEN** that process is killed
- **AND** the platform's serving unit is still answering afterwards

#### Scenario: a sandbox hits its own limit first {#deployment/FR-017/S2}

- **WHEN** tenant code in a sandbox allocates beyond the sandbox's memory limit
- **THEN** it is killed by the cgroup limit
- **AND** no other process on the host is killed

---

### Requirement: `deployment/FR-018` — security updates install themselves; restarts stay deliberate

The host MUST apply security updates unattended, and MUST NOT reboot or restart
the platform's serving unit as part of doing so. A pending restart MUST be
visible to an operator rather than silent.

Both halves matter and they pull against each other. An unpatched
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
identifier in a form readable from the running node.

A pipeline that tests one tree and builds another is not a gate, it is two
unrelated jobs that happen to run in order. The failure is quiet: both stages
go green, and the thing serving traffic was never the thing anything asserted
against.

⚠️ **"The deploy job checks out the same ref" is not the same claim.** A branch
moves. If the deploy stage resolves a ref rather than receiving a commit, a push
that lands between the two stages ships an untested tree with a green pipeline
above it.

#### Scenario: the running node names the commit that was tested {#deployment/FR-020/S1}

- **WHEN** a deployment completes
- **THEN** the commit the running release reports equals the commit the test
  stage ran against
- **AND** that value is readable from the node without consulting the pipeline

#### Scenario: a ref that moved mid-pipeline does not ship {#deployment/FR-020/S2}

- **WHEN** the branch advances after the test stage and before the deploy stage
- **THEN** the deploy stage builds the original commit, or it refuses
- **AND** it MUST NOT build whatever the ref now points at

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

⚠️ **Both directions matter.** A build account that cannot read secrets but can
restart the platform is a denial-of-service primitive for anyone who can open a
merge request. A deploy account with a general `sudo` is the same account as
root with extra steps.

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

`migrate-from-a-release-not-a-mix-task` establishes `mise.toml` as that pin
precisely because the versions were literals at three points in a CI file. A
migration that copies the literals into a new CI file has moved the defect, not
fixed it.

#### Scenario: changing the pin changes what the pipeline builds under {#deployment/FR-024/S1}

- **WHEN** the pinned version is changed in the single pin file
- **THEN** the pipeline builds under the new version with no other edit
- **AND** no pipeline file names a version

---

### Requirement: `deployment/FR-025` — the gate does not get weaker by moving

Every check the previous pipeline ran MUST run in the new one, at the same
trigger, with the same exclusions. A check that is dropped MUST be dropped by a
recorded decision, not by a job that was not carried over.

A pipeline migration is the easiest place in a project to lose coverage,
because the evidence of loss is an absence and the signal is green. This
repository has a specific instance already: two `env:` keys in one job mapping
made GitHub reject the whole file, `jobs.total_count` was zero on every branch,
and the run still rendered as an ordinary red X — read as "CI is red" for six
days rather than "CI is off".

#### Scenario: every previous job has a successor {#deployment/FR-025/S1}

- **WHEN** the new pipeline definition is compared against the previous ones
- **THEN** every job, matrix entry and scheduled run has a successor or a
  recorded decision to drop it
- **AND** the test exclusions and tier switches are unchanged

#### Scenario: the old pipeline is removed only after the new one has run green {#deployment/FR-025/S2}

- **WHEN** the previous pipeline definitions are removed
- **THEN** the new pipeline has already completed a full green run on the same
  commit
- **AND** at no point does the repository have no gate

---

### Requirement: `deployment/FR-026` — a failed deployment leaves the previous release serving

The deploy stage MUST verify the new release answers before it is considered
deployed, and MUST restore the previous release when it does not. The previous
release MUST remain installed and startable without a rebuild.

A restart that fails leaves nothing serving, and the pipeline that caused it has
already reported. The deployment is not the restart; it is the restart plus the
proof, and without the second half the first half is an outage with a green
checkmark above it.

⚠️ **"The unit started" is not the proof.** systemd reports a process that
executed, which for the BEAM is true well before the endpoint accepts a
connection — and true forever for a node that boots and then refuses a
misconfiguration.

#### Scenario: a release that does not answer is rolled back {#deployment/FR-026/S1}

- **WHEN** the newly installed release fails to answer within the deploy stage's
  health window
- **THEN** the previous release is restored and answers
- **AND** the pipeline reports failure

#### Scenario: rollback needs no rebuild {#deployment/FR-026/S2}

- **WHEN** a rollback is performed
- **THEN** it completes without compiling anything
- **AND** the restored release reports the commit it was built from
