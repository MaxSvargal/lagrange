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

### Requirement: `deployment/FR-006` — the host's capabilities are read from the running kernel, never assumed by the installer

Provisioning MUST verify each kernel facility it arranged by probing for it
afterwards, and MUST refuse to report a provisioned host when a probe fails.
Re-running MUST change nothing. The units and fstab lines provisioning
writes MUST load without a systemd warning.

The facilities are cgroup v2 delegation, unprivileged user namespaces, and a
lingering session for `systemd-run --user`. `ExSandbox.Mechanism.Beam` asks the
kernel for all three and refuses to run rather than confining partially — which
means a half-provisioned host produces a platform that starts, serves Studio,
accepts a build, and refuses every sandbox. The installer is the only component
positioned to catch that, because it is the only one that knows what it just
tried to do.

Evidence: [2026-10-23-run-ci-through-the-gates](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-23-run-ci-through-the-gates/specs/deployment/spec.md).

#### Scenario: a host that cannot confine is not a provisioned host {#deployment/FR-006/S1}

- **WHEN** provisioning completes on a host where any of cgroup v2 delegation,
  unprivileged user namespaces, or the lingering user session is unavailable
- **THEN** it reports failure naming the facility
- **AND** it MUST NOT leave the platform's serving unit enabled

#### Scenario: provisioning twice leaves the same host {#deployment/FR-006/S2}

- **WHEN** the provisioning run is executed a second time against a host it
  already provisioned
- **THEN** it makes no change and reports success

#### Scenario: systemd reloads a provisioned host without a warning {#deployment/FR-006/S3}

- **WHEN** systemd reloads its units on a host provisioning converged,
  including one an earlier provisioning run left
- **THEN** no slice the run wrote asks for delegation, and no storage image's
  fstab line asks for a filesystem check
- **AND** a second run changes nothing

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

Evidence: [2026-10-08-stand-up-the-production-host](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

The gate is `LagrangeWeb.InternalEndpoint`, bound to a loopback address by
`config/config.exs`, with `LagrangeWeb.InternalEndpoint.Guard` refusing to boot on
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

Evidence: [2026-10-08-stand-up-the-production-host](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-08-stand-up-the-production-host/specs/deployment/spec.md).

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

The host MUST keep an active LSM, a loaded seccomp filter, `nft` on `PATH`,
and MUST permit the unprivileged user namespace `bwrap --unshare-user`
requires. The sandbox gateway's carrier (`let-sandboxes-outlive-a-deploy` D6)
replaces `pasta` and `/dev/net/tun`, which the host no longer needs. The
evidence is the sentence `ExSandbox.Hardening.tier/0` produces, which is
recorded into each sandbox's own state.

Evidence: [2026-10-23-run-ci-through-the-gates](https://github.com/GravitinoUp/axonn.io-elixir/blob/897448d923e92fef190fbe1989349b64610eb495/openspec/changes/archive/2026-10-23-run-ci-through-the-gates/specs/deployment/spec.md).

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
a command line, or in the repository. The one exception is the secret escrow:
the repository MAY hold it, and every value in it MUST be encrypted to keys
held neither on the host nor in the repository.

The sandbox side of this is already solved and is not restated here:
`ExSandbox.Hardening.Linux` launches tenant processes under `env -i` with an
allowlist, and refuses a `granted_env` carrying any of `SECRET`, `PASSWORD`,
`DATABASE_URL`, `API_KEY`, `TOKEN`, `CREDENTIAL`, `PRIVATE_KEY`,
`RELEASE_COOKIE` or `ERLANG_COOKIE` as a substring. What this requirement
covers is the other half — how the value reaches the platform in the first
place — where nothing in the codebase is positioned to enforce anything.

#### Scenario: no secret is readable by an account that does not need it {#deployment/FR-016/S1}

- **WHEN** every file the provisioning run placed is enumerated with its mode
  and owner
- **THEN** no file containing a credential is readable by any account other than
  the one whose process consumes it

#### Scenario: the release's cookie is not a constant {#deployment/FR-016/S2}

- **WHEN** the running node's distribution cookie is compared with the one in
  the built artifact's `releases/COOKIE`
- **THEN** the running value came from the host, not from the build

#### Scenario: the escrow in the repository holds no plaintext value {#deployment/FR-016/S3}

- **WHEN** every tracked file in the repository is read
- **THEN** the only file holding a platform secret is the escrow, and every
  secret value in it is ciphertext
- **AND** the check fails naming the file and the key of any value that is not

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

### Requirement: `deployment/FR-145` — a deploy takes the product's backup before setup

`release.sh activate` SHALL dump the product's database, through the unit the backups role installs, before it runs setup. A failed dump SHALL stop the deploy before setup, with the old release still serving. The unit SHALL exist exactly while backups are enabled, and with no unit the deploy SHALL proceed and say so. The dump SHALL cover only the deploying product, so that one product's failed dump stops no other product's deploy. `rollback` and `--no-start` run no setup and take no backup.

#### Scenario: the backup fails {#deployment/FR-145/S1}
- **WHEN** `release.sh activate` starts `<product>-backup-before-setup.service` and it fails
- **THEN** setup does not start, no slot starts, `current` still names the old release, and the error names the unit and the old release

#### Scenario: no backup unit on the host {#deployment/FR-145/S2}
- **WHEN** `release.sh activate` runs where `<product>-backup-before-setup.service` is not installed
- **THEN** the deploy proceeds through setup and its output says no backup was taken

#### Scenario: the unit follows the setting {#deployment/FR-145/S3}
- **WHEN** the backups role converges with `lagrange_backups_enabled` true for two products
- **THEN** each product has a unit whose `ExecStart` dumps that product alone, and the cutover account may start its own; with the setting false the role removes them

#### Scenario: a dump for one product leaves the other {#deployment/FR-145/S4}
- **WHEN** `<host>-product-dumps demo` runs on a host that also carries `shop`, whose dump would fail
- **THEN** it exits 0 having dumped only `demo`, while with no argument it dumps both and exits non-zero naming `shop`

### Requirement: `deployment/FR-146` — a rewrite of the release environment keeps the previous file through the overlap

A converge that changes `/etc/<product>/<product>.env` SHALL keep the file it replaced at `<product>.env.previous`, with the same mode and owner. The copy SHALL be removed by the first converge that changes nothing, once the file no longer holds a rename overlap. No task SHALL print the copy or its values.

#### Scenario: the file changes {#deployment/FR-146/S1}
- **WHEN** a converge rewrites the release environment
- **THEN** `<product>.env.previous` holds the replaced bytes at mode 0600 under the file's owner, and the output carries no value

#### Scenario: the overlap ends {#deployment/FR-146/S2}
- **WHEN** a converge changes nothing and the file holds no overlap marker
- **THEN** `<product>.env.previous` is gone, while a converge over a file that still holds the marker keeps it

### Requirement: `deployment/FR-149` — `mix host.escrow_init` sets up a product's escrow keys once

`mix host.escrow_init` SHALL create an operator and a recovery age key at mode 0600 in a directory outside the repository, and write `.sops.yaml` with their public keys in the form the `escrow` role reads. It SHALL refuse, changing nothing, when `.sops.yaml` or either key exists, or when the directory is inside the repository. It SHALL print the public keys, where the private files are, and the instruction to move them offline, and never a private key.

#### Scenario: a first run {#deployment/FR-149/S1}
- **WHEN** the task runs in a repository with no `.sops.yaml`
- **THEN** both key files exist at mode 0600, and a document sops encrypts under the written `.sops.yaml` opens with either key alone, leaving `digests` in clear

#### Scenario: a run over what exists {#deployment/FR-149/S2}
- **WHEN** `.sops.yaml` or a key file exists, or the key directory resolves inside the repository
- **THEN** the task fails naming it, and no file changes

#### Scenario: what it prints {#deployment/FR-149/S3}
- **WHEN** the task succeeds
- **THEN** the output holds both public keys, both private file paths and the instruction to move them offline, and no `AGE-SECRET-KEY`

### Requirement: `deployment/FR-148` — the escrow captures the operator's settings

The `escrow` tag SHALL capture each name in `lagrange_operator_settings` that the release environment sets, whether or not the name looks like a secret, under `secrets` as `ENV.<NAME>`, so a value a converge cannot regenerate returns on a new host. Its value SHALL be encrypted like every other value and no task SHALL print it. A name a converge derives stays out, whichever list holds it.

#### Scenario: a declared setting {#deployment/FR-148/S1}
- **WHEN** `lagrange_operator_settings` names a variable the release environment sets, and its name matches no secret pattern
- **THEN** the escrow holds `ENV.<NAME>` as ciphertext and the restore's seed of the environment returns the value

#### Scenario: an undeclared or derived name {#deployment/FR-148/S2}
- **WHEN** the release environment sets a variable no list declares, or a variable named in both `lagrange_operator_settings` and `lagrange_escrow_env_derived`
- **THEN** the escrow holds no key for it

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

### Requirement: `deployment/FR-201` — a restore refuses to generate a backup passphrase

With backups on, a restore SHALL NOT generate a secret that encrypts stored copies. When such a secret's file is missing, the restore SHALL stop before generating anything and name each one missing. A secret already on the host SHALL NOT stop it, and a converge that is not a restore SHALL still generate them on a fresh host.

#### Scenario: the escrow lacks passphrases {#deployment/FR-201/S1}
- **WHEN** a restore reaches the backup secrets with the `PGBACKREST_CIPHER_PASS` and `RESTIC_PASSWORD` files missing
- **THEN** it fails naming both, and no secret file is written

#### Scenario: the passphrases are on the host {#deployment/FR-201/S2}
- **WHEN** a restore reaches the backup secrets with every passphrase file present and an access key missing
- **THEN** it does not refuse, and the access key is generated

#### Scenario: a converge on a fresh host {#deployment/FR-201/S3}
- **WHEN** a converge that is not a restore reaches the backup secrets with no file present
- **THEN** it does not refuse, and every secret is generated

### Requirement: `deployment/FR-211` — a host that holds backups refuses to generate a new passphrase

With backups on, a converge SHALL NOT generate a secret that encrypts stored copies when the file that carries that secret to its tool is already on the host. `PGBACKREST_CIPHER_PASS` is carried by `pgbackrest.conf`, `RESTIC_PASSWORD` by the restic environment, and `RCLONE_CRYPT_PASSWORD` and `RCLONE_CRYPT_SALT` by the rclone environment. The converge SHALL stop before any secret is generated and before any of those files is rewritten, name each secret and file, and point at the escrow or the restore page. A secret on the host, or one whose file is not on the host, SHALL NOT stop it, and `--check` SHALL NOT refuse.

#### Scenario: a carrying file without its secret {#deployment/FR-211/S1}
- **WHEN** a converge reaches the backup secrets with `pgbackrest.conf`, the restic environment or the rclone environment present and the matching secret file missing
- **THEN** it fails naming that secret and file, the escrow and the restore page, no secret file is written, and the file is unchanged

#### Scenario: the secrets are on the host {#deployment/FR-211/S2}
- **WHEN** a converge reaches the backup secrets with all three files and every passphrase file present and an access key missing
- **THEN** it does not refuse, the access key is generated, and each passphrase keeps its value

#### Scenario: a fresh host {#deployment/FR-211/S3}
- **WHEN** a converge reaches the backup secrets with a passphrase's file and its secret file both missing
- **THEN** it does not refuse and that passphrase is generated, whichever other files exist

#### Scenario: a check {#deployment/FR-211/S4}
- **WHEN** `--check` reaches the backup secrets with a carrying file present and its secret file missing
- **THEN** it does not refuse and writes nothing

### Requirement: `deployment/FR-212` — a host that has converged refuses to replace a secret its data or logins depend on

A row of `lagrange_generated_secrets` marked `irreplaceable` holds stored data or a login the host cannot reset by writing its file. When `lagrange_restore_env_file` exists and a marked row has no secret file, a converge that is not a restore SHALL stop before any secret is generated, after renamed files have been adopted, and name each secret and the environment file, the escrow and the restore page. An unmarked row, or one with `irreplaceable: false`, SHALL NOT stop it, a host without that file SHALL still generate, a restore SHALL NOT refuse here, and `--check` SHALL NOT refuse.

#### Scenario: a marked secret is missing {#deployment/FR-212/S1}
- **WHEN** a converge reaches the generated secrets with the release environment present and a marked row's file missing
- **THEN** it fails naming that secret, the file, the escrow and the restore page, no secret file is written, and the environment is unchanged

#### Scenario: a renamed file still counts as held {#deployment/FR-212/S2}
- **WHEN** a marked row's file is missing and its former file under `lagrange_env_renames` exists
- **THEN** the file is adopted, the converge does not refuse, and the row keeps the former value

#### Scenario: only unmarked rows are missing {#deployment/FR-212/S3}
- **WHEN** the release environment is present, every marked file is present and an unmarked file is missing
- **THEN** it does not refuse, the unmarked secret is generated, and each marked secret keeps its value

#### Scenario: a fresh host {#deployment/FR-212/S4}
- **WHEN** a converge reaches the generated secrets with no release environment and no secret file
- **THEN** it does not refuse and every secret is generated

#### Scenario: a check {#deployment/FR-212/S5}
- **WHEN** `--check` reaches the generated secrets with the release environment present and a marked file missing
- **THEN** it does not refuse and writes nothing

#### Scenario: a restore {#deployment/FR-212/S6}
- **WHEN** a restore reaches the generated secrets with the environment it seeded present and a marked file the escrow lacks
- **THEN** this refusal does not fire, and `lagrange_restore_required_secrets` stays the restore's guard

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

### Requirement: `deployment/FR-255` - a loop checkout's own plugins are installed for its account and the probe names a missing skill

For each repository an account's row names, when the account's checkout holds
`.claude-plugin/marketplace.json`, the play SHALL, as the account, add the checkout as a
marketplace unless the account already knows it at that path, and SHALL install each plugin
the checkout's `.claude/settings.json` enables from that marketplace that is not installed.
When the marketplace was known at another path, the play SHALL point it at the checkout and
update the installed plugins, and SHALL update an installed plugin whose recorded commit differs from the checkout's `HEAD`. The task SHALL report changed only when it ran a command, and
under check mode SHALL run none. A command that fails SHALL NOT fail the play: the play SHALL
print a `warning:` naming the account, the repository and the error. `mix host.probe --loop`
SHALL print a `skill:<repository>` row per repository, `fail` when `lagrange-lane-protocol`
is neither under the checkout's `.claude/skills/` nor in an installed plugin the checkout's
settings enable, and `ok` otherwise.

#### Scenario: the checkout becomes the marketplace and its plugin is installed {#deployment/FR-255/S1}
- **GIVEN** `dev1`'s checkout holds a marketplace and settings enabling one of its plugins, and the account knows no marketplace
- **WHEN** the loop play converges, and then converges again
- **THEN** the first adds the marketplace at the checkout and installs the plugin and reports changed, and the second runs no plugin command and reports no change; a checkout with no marketplace runs none, and `--check` runs none

#### Scenario: a moved checkout re-points the marketplace {#deployment/FR-255/S2}
- **GIVEN** `dev1` knows the marketplace at another path with the plugin installed
- **WHEN** the loop play converges
- **THEN** the marketplace points at the checkout and the plugin is updated, not installed again

#### Scenario: a failed plugin command is named {#deployment/FR-255/S3}
- **GIVEN** `claude plugin marketplace add` exits 1 for `dev1`
- **WHEN** the loop play converges
- **THEN** it exits 0 with a `warning:` naming `dev1`, the repository and the error, and the setup still runs

#### Scenario: the probe fails an account whose skill does not resolve {#deployment/FR-255/S4}
- **GIVEN** one account whose enabled plugin is installed and holds the skill, and another whose enabled plugin is not installed
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints an `ok` `skill:` row for the first and a `fail` row naming the next converge for the second

### Requirement: `deployment/FR-256` - a loop account starts and awaits a prepush run with one command

For each account whose row works in a repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-prepush`, write the account's `~/.config/lagrange/prepush.env` from the row, the role's variables and the account's uid, and clone the repository's mirror to the account's prepush directory when it is missing. `lagrange-prepush BRANCH [SHA]`, run by the account, SHALL start the transient user unit `lagrange-prepush-<shortsha>` and return at once, printing the unit, the log path and the exit path. The unit SHALL fetch the branch, check out the sha detached, clean the clone except `deps` and `_build`, run `mix deps.get` and `mix prepush`, write the output to `prepush-<shortsha>.log` and the chain's status to `prepush-<shortsha>.exit`. A start while a `lagrange-prepush-*` unit of the account is active SHALL be refused naming that unit. `lagrange-prepush --wait SHORTSHA` SHALL block until the exit file exists, print the log's failing lines when the code is not 0, and exit with that code.

#### Scenario: the converge prepares the account {#deployment/FR-256/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in, and a mirror holding a branch
- **WHEN** the loop play converges, and then converges again
- **THEN** the helper is installed, `dev1`'s settings file names its clone, logs, engine socket and `lagrange-as`, the clone exists, and the second converge reports no change; an account without such a repository gets no settings file

#### Scenario: a start returns at once with the paths and the unit runs the chain {#deployment/FR-256/S2}
- **GIVEN** the converged account and a branch on the mirror
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it prints the unit `lagrange-prepush-<shortsha>`, the log and the exit path, the unit was started with the clone as its working directory and the engine socket in its environment, and the log shows the fetch, the detached checkout of the branch's sha, `mix deps.get` and `mix prepush` in that order, and the exit file holds 0

#### Scenario: a second concurrent run is refused {#deployment/FR-256/S3}
- **GIVEN** a `lagrange-prepush-*` unit of the account is active
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it exits non-zero naming the active unit and starts nothing

#### Scenario: wait returns the recorded code and names the failing lines {#deployment/FR-256/S4}
- **GIVEN** a run whose `mix prepush` fails
- **WHEN** `lagrange-prepush --wait SHORTSHA` runs
- **THEN** it exits with the recorded code and prints the log's failing lines, and for a passing run exits 0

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

### Requirement: `deployment/FR-259` - a loop account runs one prepush per seat

The `loop_host` play SHALL make `lagrange_loop_prepush_seats` (default 2) prepush clones per account, `~/prepush/<repo>` and `~/prepush/<repo>-N` from 2, each with the `server` remote, and write the count to `PREPUSH_SEATS`. `lagrange-prepush BRANCH [SHA]` SHALL run in the first seat without an active unit and record the seat, and with every seat busy SHALL refuse, name the running units and start nothing.

#### Scenario: the converge makes a clone per seat {#deployment/FR-259/S1}
- **WHEN** the play converges a repository marked `prepush` with two seats, twice
- **THEN** both clones exist with the `server` remote at the mirror, no third exists, and the second converge changes nothing

#### Scenario: a second run takes the second seat {#deployment/FR-259/S2}
- **WHEN** a unit is active in seat 1 and `lagrange-prepush` starts another branch
- **THEN** its unit runs in the second clone, the seat file says 2, and the first clone is untouched

### Requirement: `deployment/FR-261` - a prepush run can be cancelled

`lagrange-prepush --cancel SHORTSHA` SHALL stop an active unit and write exit code 130 to its exit file unless the unit wrote one, so `--wait` returns 130. A unit that is not active SHALL be refused.

#### Scenario: cancel stops the unit and wait returns {#deployment/FR-261/S1}
- **WHEN** a unit is active and `--cancel` names it, then `--wait` names it
- **THEN** the unit is stopped, the exit file holds 130 and `--wait` exits 130

### Requirement: `deployment/FR-263` - every seat clone of a repository shares one recorded-pass store

For the repository marked `prepush: true`, the `loop_host` play SHALL create `<lagrange_loop_mirror_root>/<repo>.passes` as a directory owned by `lagrange_loop_mirror_owner`, group `lagrange_loop_group`, mode 2775, write its path to `PREPUSH_PASSES` in each prepush account's settings, and change nothing on a second converge. Before it starts a run, `lagrange-prepush` SHALL make `.git/lagrange-test-passes`, `-skipped`, `-failed`, `-durations`, `-steady` and `-steps` of the chosen seat clone symlinks to the same-named entries under `PREPUSH_PASSES`, creating them; a real directory found there SHALL be merged into the shared one, keeping files the shared one holds, and replaced by the link. The helper and the unit it starts SHALL run with umask 002.

#### Scenario: the converge makes the shared directory {#deployment/FR-263/S1}
- **GIVEN** a prepush repository and an account with two seats
- **WHEN** the loop host converges, twice
- **THEN** `<repo>.passes` exists with mode 2775 and `PREPUSH_PASSES` names it; the second converge changes nothing

#### Scenario: two seats keep one store {#deployment/FR-263/S2}
- **GIVEN** a converged host and runs started in seats 1 and 2
- **WHEN** a pass is recorded through seat 1's `.git/lagrange-test-passes`
- **THEN** both seats' stores are symlinks to the shared directory and seat 2 sees the pass

#### Scenario: an existing store is merged {#deployment/FR-263/S3}
- **GIVEN** a seat clone with a real pass directory and a shared directory holding other passes
- **WHEN** a run starts in that seat
- **THEN** the shared directory holds both sets, the seat's store is a symlink, and a second run changes nothing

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

### Requirement: `deployment/FR-305` - a mirror-only repository row makes no checkout

A `lagrange_loop_repos` row MAY carry `checkout`, a boolean defaulting to
true. With `checkout: false` the `loop_host` role SHALL still create the
row's mirror and honour `git_insteadof` urls naming it, and SHALL make no
clone, no `mix lagrange.loop setup` and no loop for it. The loop rows check
SHALL refuse, naming the row, a `checkout` that is not a boolean.

#### Scenario: a mirror-only row is mirrored and not cloned {#deployment/FR-305/S1}
- **GIVEN** rows `lagrange` and `ash_sdui` with `checkout: false`
- **WHEN** the role lists the rows it checks out
- **THEN** only `lagrange` is in the list the account tasks clone and set up, while the mirror and `git_insteadof` tasks still read every row

#### Scenario: a checkout that is not a boolean is refused {#deployment/FR-305/S2}
- **GIVEN** a row whose `checkout` is the string `no`
- **WHEN** the loop rows check runs
- **THEN** it refuses naming the row

### Requirement: `deployment/FR-306` - an apt source that does not answer warns and does not stop the converge

Every apt refresh in the host roles SHALL be a task of its own that does not fail the run when a source is unreachable, and that is followed by a task that prints a warning naming the failed refresh and the module's message. The task that installs packages SHALL NOT refresh the index, and SHALL still fail when a package it names is not installable.

#### Scenario: no install task refreshes the index {#deployment/FR-306/S1}
- **GIVEN** the apt tasks of every host role
- **WHEN** a task installs or holds packages
- **THEN** it does not set `update_cache`, so a package missing after a failed refresh fails there

#### Scenario: a refresh that fails warns and the run goes on {#deployment/FR-306/S2}
- **GIVEN** a task with `update_cache: true`
- **WHEN** a source does not answer and the refresh fails
- **THEN** the task ignores the error, registers its result, and a following task prints the warning when that result failed, so the converge passes with the warning when the packages are present

### Requirement: `deployment/FR-349` - run and gate units live in a slice sized by the role

The `loop_host` role SHALL write `lagrange-runs.slice` with `MemoryHigh` and
`MemoryMax` below those of `app.slice`, and the watch SHALL start run and
gate units in it, the staging `prepush` included. A watch unit SHALL NOT be a
member of it. A second converge SHALL report no change.

#### Scenario: the slice is written {#deployment/FR-349/S1}
- **GIVEN** a loop host row
- **WHEN** the role converges twice
- **THEN** the slice file holds both limits, below those of `app.slice`, and the second converge reports no change

#### Scenario: pressure hits a run {#deployment/FR-349/S2}
- **GIVEN** a run unit started by the watch
- **WHEN** `systemctl --user show` reads its `Slice`
- **THEN** it is `lagrange-runs.slice` and the watch unit's is not

#### Scenario: the staging prepush runs in its own unit {#deployment/FR-349/S3}
- **GIVEN** a watch on a host with a user manager and a staging head with no `prepush` verdict
- **WHEN** the watch grades the head
- **THEN** the `prepush` runs in its own scope unit in `lagrange-runs.slice`, not in the watch's unit

### Requirement: `deployment/FR-317` - the prepush seat count binds every start

`lagrange-prepush` SHALL hold a lock from reading the active units to starting its own, and SHALL count every active `lagrange-prepush-*` unit, whatever seat it records and whoever started it, `lagrange-green` included. A start while that count is `PREPUSH_SEATS` or more SHALL be refused, naming the running units, and SHALL start nothing, so starts that arrive together never run more units than seats.

#### Scenario: units with no recorded seat fill the seats {#deployment/FR-317/S1}
- **GIVEN** `PREPUSH_SEATS=2` and two active prepush units that record no seat
- **WHEN** a start arrives
- **THEN** it is refused naming `all 2 seats` and `systemd-run` is not called

#### Scenario: starts that arrive together stay within the seats {#deployment/FR-317/S2}
- **GIVEN** `PREPUSH_SEATS=2` and three starts of different branches at once
- **WHEN** they all run
- **THEN** exactly two start a unit and one is refused

#### Scenario: a stale start lock is taken over {#deployment/FR-317/S3}
- **GIVEN** a start lock left by a holder that is gone: a dead pid, or no pid and older than a minute
- **WHEN** a start arrives
- **THEN** it takes the lock and starts its unit

### Requirement: `deployment/FR-318` - a newer commit supersedes the older proof of its branch

A start of a branch other than `main` SHALL cancel, as `--cancel` does, each active run of the same branch whose sha is an ancestor of the new sha, and SHALL append `superseded by <short>` to that run's log; the cancelled run's exit file SHALL hold 130. A run of `main` SHALL never be cancelled by a start.

#### Scenario: a descendant cancels its ancestor's proof {#deployment/FR-318/S1}
- **GIVEN** an active run of a commit on branch `lane`
- **WHEN** a start arrives for a descendant commit of branch `lane`
- **THEN** the older run's exit file holds 130, its log holds `superseded by <short>`, and the new unit starts

#### Scenario: a run of main is left alone {#deployment/FR-318/S2}
- **GIVEN** an active run of a commit on `main`
- **WHEN** a start arrives for a descendant commit of `main`
- **THEN** the older run is not cancelled and the new unit starts

#### Scenario: a run that is not an ancestor is left alone {#deployment/FR-318/S3}
- **GIVEN** an active run of a commit on branch `lane`
- **WHEN** a start arrives for a sibling commit of branch `lane`
- **THEN** the older run is not cancelled

### Requirement: `deployment/FR-376` - a loop host whose connections do not fit its cluster is refused

Before any command runs, a loop host's declaration SHALL be refused
when its loop cluster's connection budget exceeds the cluster's
`max_connections` less its reserve. The budget SHALL be the loop
database's limit (`deployment/FR-377`), plus the heavy runs times
what one gate needs free, plus each staging's `POOL_SIZE`, ten where
the staging sets none. The refusal SHALL name every figure and the
variable that raises the cluster's share. Each figure SHALL be the
inventory's variable, else the role's default.

#### Scenario: the dev server's rows {#deployment/FR-376/S1}
- **GIVEN** two accounts of 16 turns, two watching repositories, three heavy runs, a staging of pool 5 and `lagrange_loop_db_max_connections: 400`
- **WHEN** the declaration loads with a run pool of 2, and again with a run pool of 10
- **THEN** the first loads, and the second is refused with budget 397 over 380, naming the loop database's 344 as 32 turns x 10, 2 watches x 4 and 16 for commands, 3 heavy runs x 16, staging 5, max_connections 400 and reserve 20

#### Scenario: the role's defaults {#deployment/FR-376/S2}
- **GIVEN** rows that name no connection figure, and the dev server's rows on the default cluster of 200
- **WHEN** each declaration loads, and the dev server's again with 32 turns per account
- **THEN** both load, and the third is refused naming `lagrange_loop_db_max_connections`

#### Scenario: a staging without a pool size {#deployment/FR-376/S3}
- **GIVEN** one account of 4 turns, a staging with no `POOL_SIZE` and one with `POOL_SIZE` 3
- **WHEN** the budget is counted
- **THEN** the stagings count 13 and the loop database 24

### Requirement: `deployment/FR-377` - the loop database is held to the loop's connections

The databases role SHALL give the loop owner's database a
`CONNECTION LIMIT` of each account's turns times a run's pool, plus
each watching repository with a checkout times a watch's pool, plus
the one-off commands' share, the same figure the budget counts
(`deployment/FR-376`). It SHALL give the loop owner's role an
`idle_session_timeout`. The cluster's other databases, which the
gates use, keep the rest.

#### Scenario: the limit the budget counts {#deployment/FR-377/S1}
- **GIVEN** the dev server's rows: two accounts of 16 turns, two watching repositories, a watching row without a checkout and a row without watch
- **WHEN** the databases role converges the loop owner
- **THEN** `lagrange_loop_dev1` gets connection limit 88, the budget's figure for the same rows, the owner role gets `idle_session_timeout` `15min`, and rows that declare nothing give 48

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

### Requirement: `deployment/FR-379` - the loop database's limit never locks out an open session

The databases role SHALL count the sessions open on the loop owner's
database and SHALL set its `CONNECTION LIMIT` to the larger of
`deployment/FR-377`'s figure and that count plus the reserve, so a
converge never leaves a new session refused while old ones are open.
When it holds the limit above `deployment/FR-377`'s figure, it SHALL
print one line saying so and that the limit drops to that figure on a
later converge once the old sessions end. The budget SHALL count the
limit the role sets.

#### Scenario: old sessions above the computed limit {#deployment/FR-379/S1}
- **GIVEN** the dev server's rows, which compute a limit of 88, and 240 sessions open on `lagrange_loop_dev1`
- **WHEN** the databases role converges the loop owner
- **THEN** the database's connection limit is 260, the budget's figure for the same rows and sessions, and the converge prints that the limit will drop on a later converge once old sessions end

#### Scenario: few sessions leave the computed limit {#deployment/FR-379/S2}
- **GIVEN** the same rows and 10 sessions open
- **WHEN** the databases role converges the loop owner
- **THEN** the limit is 88 and no such line is printed

#### Scenario: the budget counts the held limit {#deployment/FR-379/S3}
- **GIVEN** one account of 4 turns, which computes a loop database of 24, and 240 open sessions
- **WHEN** the budget is counted with the open sessions
- **THEN** the loop database counts 260, and the whole budget adds the heavy runs' share to it; with 4 open sessions it counts 24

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

### Requirement: `deployment/FR-345` - a loop host serves a row's staging behind basic auth

When a loop repository row carries `serve:` with `domain`, `port`, `release`
and `migrate`, the `loop_host` role SHALL create a nologin account named after
the row outside the loop group, a database `<row>_staging` with an owner role
and an app role on the loop's Postgres cluster, the env names under `generate`
and the database passwords generated once on the host into a file only root
and the account read, a basic-auth password generated once into a file only
root reads, a Caddy site for `domain` that asks for basic auth and sets
`X-Robots-Tag: noindex` before it proxies to `127.0.0.1:port`, inbound 80 and
443 on the firewall, and a unit `<row>-serve` in a slice capped at 2G of
memory. A second converge SHALL change nothing and SHALL NOT regenerate a
secret. `LagrangeHost.LoopRows.check/1` SHALL refuse a `serve:` that misses
one of the four keys, names a reserved or slot port, reuses the loop group or
an account as the row name, or lists a `generate` entry that is not an env
name.

#### Scenario: the staging asks for a password {#deployment/FR-345/S1}

- GIVEN a loop row `shop` with `serve: [domain: "shop.example.test", port: 4950, release: "shop", migrate: "Shop.Release.migrate()"]`
- WHEN the loop host converges
- THEN a request to `shop.example.test` without credentials gets 401, the Caddy site proxies to `127.0.0.1:4950`, and the unit `shop-serve` runs as `shop`

#### Scenario: a second converge keeps the secrets {#deployment/FR-345/S2}

- GIVEN the converged host of S1
- WHEN it converges again
- THEN every task reports no change and the generated env file is byte-for-byte the same

#### Scenario: a bad serve row is refused before the play {#deployment/FR-345/S3}

- GIVEN a row whose `serve:` names port 5432
- WHEN `LoopRows.check/1` reads the rows
- THEN it fails naming the row and the reserved port

### Requirement: `deployment/FR-346` - installing a row's release swaps back on a failed probe

`lagrange-serve ROW DIR`, run by the loop owner through sudo, SHALL install the
release in DIR as a new release of ROW, run ROW's `migrate` as ROW's account
with the owner role, point `current` at it, restart `<row>-serve` and probe
`127.0.0.1:port`. When the probe gets no answer below 500 within 60 seconds it
SHALL point `current` back at the previous release, restart the unit and exit
1. It SHALL keep the three newest releases. The sudoers entry SHALL allow the
loop owner this command and no other.

#### Scenario: a good release serves {#deployment/FR-346/S1}

- GIVEN a serving row with release R1 current
- WHEN the owner runs `lagrange-serve shop DIR` with a release that answers 200
- THEN `current` names the new release and the command exits 0

#### Scenario: a broken release is swapped back {#deployment/FR-346/S2}

- GIVEN a serving row with release R1 current
- WHEN the owner runs `lagrange-serve shop DIR` with a release that never answers
- THEN `current` names R1 again, the unit runs R1 and the command exits 1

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

### Requirement: `deployment/FR-405` - the loop host's apt packages are the platform's, the extensions' and the host's, merged

The base role SHALL install `lagrange_base_packages + lagrange_base_extra_packages + lagrange_base_host_packages`. A roles manifest MAY name `packages:`, a list of apt packages. The loop play SHALL set `lagrange_base_extra_packages` to the manifests' lists concatenated in manifest order, each package once, and a manifest whose extension the product does not register SHALL add none. `lagrange_base_host_packages` SHALL default to `[]` in the base role, SHALL be set by no generated play, and is for an inventory's `group_vars`.

#### Scenario: the loop play merges every registered manifest's packages {#deployment/FR-405/S1}
- **GIVEN** the kernel's manifest, a registered extension naming `ghostscript` and `zip`, and a product manifest naming `qpdf` and `poppler-utils`
- **WHEN** the loop play is derived
- **THEN** its `lagrange_base_extra_packages` holds the kernel's packages, `ghostscript`, `qpdf` and `poppler-utils`, each once, in that order
- **AND** an extension the product does not register adds nothing

#### Scenario: no generated play sets the host part {#deployment/FR-405/S2}
- **WHEN** the loop play is derived
- **THEN** it does not set `lagrange_base_host_packages`
- **AND** the base role's default for it is the empty list

#### Scenario: the apt task installs the sum {#deployment/FR-405/S3}
- **GIVEN** an inventory setting `lagrange_base_host_packages` to `qpdf` and `poppler-utils`
- **WHEN** the base role's apt task is read
- **THEN** it installs the base list, the play's list and the host's list together

### Requirement: `deployment/FR-407` - the loop account's logs directory has one state a converge reaches and keeps

The `loop_host` play SHALL create the account's logs directory (`lagrange_loop_logs_dir`) from its prepush and lane-gate tasks with group `lagrange_loop_group` and mode 2775 when the account has pool users (a `lagrange_loop_claude_accounts` row with a `user`), the state the task that shares the checkout's directory with the loop group sets, and with the account's own group and mode 0755 otherwise. A second converge SHALL report no change for the logs directory. The directory above the prepush clones and the one above the lane-gate clones SHALL keep the account's group and mode 0755.

#### Scenario: an account with pool users gets the shared logs directory once {#deployment/FR-407/S1}
- **GIVEN** an account whose loop has a pool user, a prepush repository and a lane-gate repository, and a checkout under the same parent as the logs directory
- **WHEN** the loop play converges, and then converges again
- **THEN** the logs directory has group `lagrange_loop_group` and mode 2775 after the first converge, the second converge reports no change for it from the prepush, lane-gate and share tasks, and `~/prepush` and `~/lane-gate` stay 0755

#### Scenario: an account without pool users keeps a private logs directory {#deployment/FR-407/S2}
- **GIVEN** an account whose loop has no pool user and a prepush repository
- **WHEN** the loop play converges, and then converges again
- **THEN** the logs directory has the account's group and mode 0755, and the second converge reports no change for it

### Requirement: `deployment/FR-393` - one prepush runs per repository and branch

A start SHALL record the repository (`PREPUSH_REPO`) beside the branch of its run. A start of a branch other than `main` SHALL be refused, exit 2 and start or enqueue nothing, while a run of the same repository and branch whose sha is neither the new sha nor an ancestor of it is queued or running; the refusal SHALL name that run's unit and the `lagrange-prepush --wait SHORT` command. With `--supersede`, the start SHALL instead cancel that run as `deployment/FR-318` cancels an ancestor, exit file 130 and `superseded by <short>` in its log, and start the new one. A start of a sha whose run is queued or running, on any branch including `main`, SHALL print `attached to <short>` and that run's handle, wait on it as `--wait` does and exit with its exit code, and SHALL NOT enqueue, start a unit or remove any of that run's files.

#### Scenario: a sibling start is refused {#deployment/FR-393/S1}
- **GIVEN** a running prepush of commit A on branch `lane` of repository `resher`
- **WHEN** a start arrives for commit B on `lane` of `resher`, where B is not a descendant of A
- **THEN** it exits 2 naming `lagrange-prepush-<A>` and `lagrange-prepush --wait <A>`, no unit or queue entry for B exists, and A's run goes on

#### Scenario: a sibling start supersedes on request {#deployment/FR-393/S2}
- **GIVEN** the run of S1
- **WHEN** the start for B runs with `--supersede`
- **THEN** A's exit file holds 130, A's log ends with `superseded by <B>`, and a unit for B starts

#### Scenario: a same-sha start attaches {#deployment/FR-393/S3}
- **GIVEN** a running prepush of commit A whose log holds 200 lines, once on branch `lane` and once on `main`
- **WHEN** a start arrives for A on the same branch
- **THEN** it prints `attached to <A>` with A's unit, log and exit file, the log still holds its 200 lines, exactly one unit for A is active, and when A ends with exit 3 the start exits 3

#### Scenario: another repository's branch of one name is not the same branch {#deployment/FR-393/S4}
- **GIVEN** a running prepush of commit A on branch `lane` of repository `resher`
- **WHEN** a start arrives for commit C on branch `lane` of repository `lagrange`
- **THEN** it is not refused and a unit for C starts

#### Scenario: a queued sibling is refused too {#deployment/FR-393/S5}
- **GIVEN** a heavy-run queue, every seat busy and a queued run of commit A on branch `lane`
- **WHEN** a start arrives for a sibling commit B on `lane`
- **THEN** it exits 2 naming A's queue id, and the queue holds one entry for `lane`

#### Scenario: a queued sibling is superseded on request {#deployment/FR-393/S6}
- **GIVEN** the queued run of S5
- **WHEN** the start for B runs with `--supersede`
- **THEN** `mix gatehouse.heavy wait` on A's id exits 130, A's log holds `superseded by <B>`, and B is queued

#### Scenario: a same-sha start on the queue path keeps the run's files {#deployment/FR-393/S7}
- **GIVEN** a heavy-run queue and a queued run of commit A whose `.queue`, `.branch` and `.repo` files exist
- **WHEN** a start arrives for A
- **THEN** it prints `attached to <A>` with A's queue id, the queue holds one entry for A, A's files are unchanged, and the start exits as A exits

### Requirement: `deployment/FR-394` - a wait survives a lost caller

`lagrange-prepush --wait SHORT` SHALL return, each time it runs on a run that ended, the exit code of the run's exit file and the same log tail. `lagrange-prepush --attach [REPO] BRANCH` SHALL print the handle of the newest run of that repository and branch, by the time its branch file was written, and then wait on it as `--wait` does; with no such run it SHALL exit 2 naming the branch. Ending a waiting caller by a signal SHALL leave the run's unit and its files unchanged.

#### Scenario: a second wait returns the same result {#deployment/FR-394/S1}
- **GIVEN** a run of commit A that ended red with exit 3
- **WHEN** `lagrange-prepush --wait <A>` runs twice
- **THEN** both exit 3 and print the same log tail

#### Scenario: attach finds the branch's run {#deployment/FR-394/S2}
- **GIVEN** an ended run of commit A and a later running run of commit B, both on `lane` of `resher`
- **WHEN** `lagrange-prepush --attach resher lane` runs and B ends green
- **THEN** it prints B's handle, not A's, and exits 0

#### Scenario: a killed caller loses nothing {#deployment/FR-394/S3}
- **GIVEN** a running prepush of commit A and a caller blocked in `lagrange-prepush --wait <A>`
- **WHEN** the caller is sent SIGTERM and a new `--wait <A>` runs after the run ends with exit 0
- **THEN** the unit ran to its end, and the new wait exits 0

#### Scenario: attach to a branch with no run {#deployment/FR-394/S4}
- **GIVEN** no run of branch `lane` of `resher`
- **WHEN** `lagrange-prepush --attach resher lane` runs
- **THEN** it exits 2 naming `lane`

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
