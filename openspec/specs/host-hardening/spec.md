# host-hardening Specification

## Purpose
How a host's kernel, edge, firewall, accounts, secrets, memory, updates and logs are hardened and read back.

## Requirements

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

### Requirement: `deployment/FR-2029` - sshd has a brute-force guard that never bans the fleet

The `access` role SHALL install fail2ban and a jail for sshd that bans an address after 3 failed attempts within one day, for one hour that grows with each repeated ban up to four weeks. The jail SHALL never ban loopback, the address of any host in the fleet file, or an address in `lagrange_ssh_guard_allow`. The fleet's derived values SHALL carry every fleet host's address as `addresses`.

#### Scenario: the jail and its allowlist {#deployment/FR-2029/S1}
- **GIVEN** a fleet file with hosts at 130.17.17.61, 178.172.172.255 and 217.194.148.240, and `lagrange_ssh_guard_allow` holding 198.51.100.7
- **WHEN** the role renders its sshd jail from the values derived for 130.17.17.61
- **THEN** the jail is enabled with `maxretry = 3`, `findtime = 1d` and `bantime.increment = true`, and its `ignoreip` is exactly `127.0.0.1/8 ::1 130.17.17.61 178.172.172.255 217.194.148.240 198.51.100.7`

### Requirement: `deployment/FR-2024` - sshd lets in only the accounts the roles manage and the named people

On a loop host, or a host that sets `lagrange_ssh_extra_users`, the hardening drop-in SHALL hold one `AllowUsers` line naming the converge's own login, the loop owner, the loop operator, the agent accounts of `lagrange_loop_claude_accounts` and each entry of `lagrange_ssh_extra_users`, and never `root`. Before writing the drop-in the converge SHALL print what AllowUsers adds and removes, or that it is unchanged. It SHALL stop, changing no file, with a message naming each account and `lagrange_ssh_extra_users`, when an account holding a non-empty `authorized_keys` under the homes root is not in the list. The drop-in SHALL be written only when `sshd -t` accepts it. Any other host SHALL get no `AllowUsers` line.

#### Scenario: no managed account is locked out {#deployment/FR-2024/S1}
- **GIVEN** a loop host converged as `dev1` with loop owner `loop`, operator `loopops`, an agent account of user `claude3`, `lagrange_ssh_extra_users` of `dev2`, `vetin` and `root`, and `dev2` holding a key
- **WHEN** the role writes the drop-in
- **THEN** `sshd -t` accepts it, `sshd -T` allows exactly `dev1 loop loopops claude3 dev2 vetin`, and it still says `PermitRootLogin no`

#### Scenario: a converge that would lock someone out stops {#deployment/FR-2024/S2}
- **GIVEN** the host of S1 where `eve` also holds a key under the homes root, and an existing drop-in
- **WHEN** the role runs
- **THEN** the play fails saying AllowUsers would lock out `eve` and naming `lagrange_ssh_extra_users`, and the drop-in keeps its bytes

#### Scenario: the change is printed first {#deployment/FR-2024/S3}
- **GIVEN** a drop-in that allows `loop olduser`
- **WHEN** the role runs, and then runs again
- **THEN** the first run prints `AllowUsers: adds dev1 loopops claude3 dev2 vetin; removes olduser`, and the second prints `AllowUsers: unchanged`

#### Scenario: a host that is no loop host {#deployment/FR-2024/S4}
- **GIVEN** a host with no loop owner and no `lagrange_ssh_extra_users`, where an account holds a key
- **WHEN** the role writes the drop-in
- **THEN** the drop-in holds no `AllowUsers` line
