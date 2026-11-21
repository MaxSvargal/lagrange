## Context

Measured 2026-11-21. gw1 (`axonn-gw1`, launch target `axonn-gw@10.77.0.2`,
16 cores, 32 GB, 12288 MB registered) answers `ping` and `sample` from the
platform host once its user-level sandbox slice runs; the gateway role never
started it. The platform host runs `ex-sandbox-gateway.service` as the
product account under `unshare --map-auto --map-root-user`; the platform's
one `ExSandbox.Mechanism.Gateway` client talks to that socket.

`Placements.reserve/2` forced the gateway client's scope to `:local`, and
`make_room/1` did the same. Remote placement existed only for the in-process
mechanism, through `context.exec_via`, which `NodeLauncher` cannot honour:
storage, the scope, egress policing and the `/proc` check act on the host it
runs on (Axonn `add-a-second-sandbox-host`, D2 findings and the D7 amendment
of `let-sandboxes-outlive-a-deploy`).

## Evidence

- 2026-11-21, from the platform host as its product account:
  `ssh axonn-gw@10.77.0.2 -- ping` answered `pong`; `sample` answered
  `0/14336 MB` only after `axonn-sandbox.slice` was started by hand in the
  gateway account's user manager (orchestrator row in
  `~/.claude/orchestrator/decisions.tsv`, same day).
- Before this change, `Placements.reserve/2` set the gateway client's scope
  to `:local`, and `ExSandbox.Mechanism.Gateway.request/3` (v1.12.2) sent
  every request to the one client named after the module.

## Goals / Non-Goals

**Goals:** gateway-client sandboxes on a remote gateway first, the local one
on overflow, eviction in the same order; a launch that actually runs there;
the service address reachable from the platform.

**Non-Goals:** more than one platform node; moving running sandboxes between
hosts; a scheduler beyond most-free-memory; shipping the gateway release to a
remote host (the gateway step of the deploy, `lagrange-hosting-owns-its-gateway`).

## Decisions

### D1. Scopes in order

A gateway-client start tries `:remote` then `:local` without eviction, then
evicts in `:remote` and tries there, then evicts in `:local` and tries there.
A start lands where there is room before anything is stopped; a remote idle
sandbox goes before a local one. `:remote` is the remote gateways whose link
answered `hello` (`Links.ready_ids/0`); `:any` (the capacity check of
`room_for?/1`) is the local gateway and those. Local slice pressure holds
only local starts. An in-process sandbox runs in this node's host, so its
only scope is `:local`.

- Alternative: one `:any` reservation by most free memory. gw1 has more
  memory, so it would usually win, but a start would land locally while gw1
  has room whenever the local gateway reads freer, against the owner's order.

### D2. A client per remote gateway, routed by placement

ex_sandbox's client gains `request_on/4` and two MFAs in
`:gateway_client`: `route` (sandbox id to client name, `nil` for the default)
and `clients` (the other names, for `list_running/0`, which fails when any
client fails, so reconcile leaves records untouched while a link is down).
Context functions answer through the client that returned them. Lagrange's
`Links` supervisor sets both MFAs at boot, opens a `Link` and a client per
available remote gateway, and on each admission; `route/1` reads the active
placement. The placement is made before the launch and released after the
stop, so every request of a sandbox's life finds it.

`Link` is a unix socket in a 0700 directory of the platform account, each
connection bridged to `ssh -T ... <target> -- connect` through
`Remote.command/2` (ControlMaster per gateway). The launcher's `connect`
verb bridges to that host's gateway socket; the key stays `restrict`.

- Alternative: a TCP listener for the gateway on the link address. That is a
  new listener with its own authentication; the SSH key already is one.
- Alternative: socat on the platform host. A dependency for forty lines of
  Elixir.

A remote gateway takes placements only once its client's `hello` was
answered and only with an ex_sandbox that has `request_on/4`, so the pinned
v1.12.2 keeps today's behaviour and never records a placement it launches
elsewhere.

### D3. The service address

The gateway's service forward listens on the gateway host's loopback, and
`address/2` answers `127.0.0.1:port`. For a sandbox placed remotely,
`Links.address/2` names the launch target's host instead (`10.77.0.2:port`),
for the start, the slot switch and the publish candidate. On the gateway a
nat table forwards the ephemeral range arriving on the link from the
platform's link addresses to `127.0.0.1`, with `route_localnet` on the link
interface only; the input chain accepts the same.

### D4. What else a remote sandbox needs, by host part

- **The workspace.** A sandbox's workspace is a path on the platform host
  (`/var/lib/<product>/tenants`, loop-mounted, 23 GB on prod). The remote
  gateway prepares and binds it on its own host, so the same path must hold
  the same files there: D5.
- **The gateway release on the remote host.** D6.
- **Tenant Postgres.** A sandbox reaches its pooler through the socket
  directory `/run/<product>-db`, bound in read-only; its private network
  namespace reaches nothing else on the host. The remote gateway host serves
  the same path with a relay to the pooler's link address: D7.
- **Toolchain and prewarm.** The gateway role's `toolchain` and `prewarm`
  steps.
- **A platform gateway restart** does not touch a remote sandbox: it runs
  under the remote gateway. A platform restart reopens the links; the
  remote placements are kept by `register_local/0`.

### D5. The workspace over NFSv4, as the platform account

Owner answer 2026-11-21 ("OK", task 1.2): NFSv4 over WireGuard.

- The platform host exports `/var/lib/<product>/tenants` to the gateway's link
  address alone (`/etc/exports.d/<product>-gateway-<host>.exports`), with
  `all_squash,anonuid,anongid` set to the platform account. The NFS port
  (2049) opens on the link interface to that address alone.
- The gateway mounts it (`nfsvers=4.2`, hard) under a root-only directory,
  `/var/lib/<gateway account>-mounts/tenants`. Its unit binds that mount at
  `/var/lib/<product>/tenants` with `BindPaths`. Sandboxes start through
  `systemd-run --scope` from the gateway, so they inherit its mount
  namespace. No other account on the gateway host can reach the export.
- The gateway account's subuid and subgid range is read from the platform
  account's and set equal. The role refuses a host where another account's
  range or uid overlaps it.

Why `all_squash`, not `no_root_squash`, as the orchestrator first proposed.
The hand-off's `chown` cannot work over NFS under any squash setting. The
server lets only uid 0 give a file to another uid. The gateway runs as an
unprivileged account in a user namespace, so its requests never carry
uid 0. `no_root_squash` would not fix the hand-off. It would also give the
gateway host's root the platform's root over every tenant's tree.

With `all_squash` as the platform account:
- `chmod 0770` passes, because the server sees the owner.
- `chown` and `chgrp` get `EPERM`, which `Hardening.Linux.prepare_workspace/1`
  already reads as nothing to hand off.
- The sandbox reads and writes its workspace because the server checks every
  request as the owner.
- What a sandbox writes is the platform's on the platform host, so git sees
  no foreign owner.

Isolation between sandboxes on that host rests on each one's `bwrap` binding
only its own workspace, the boundary every sandbox already has. The trust
placed in the gateway account equals the platform gateway's, which owns
every workspace on the platform host.

Verified by eye, not on a host:
- whether the NFS client leaves the `chmod` owner check to the server;
- whether a write through the mount lands as the platform account. The
  role's probe read-back checks this at converge.

### D6. The gateway release on the remote host

Owner answer 2026-11-21 ("OK", task 1.2): install it in this change despite
the overlap with `lagrange-hosting-owns-its-gateway`.

The gateway role (tag `gateway_release`) installs it as follows:
- It reads the locked id with that change's `gateway.sh` `gateway_id`, from
  the controller's checkout.
- When `/opt/<product>/gateway/<id>` is absent, it packs the checkout's
  `deps/ex_sandbox`, builds `ex_sandbox_gateway` on the gateway host under
  the pinned toolchain, smokes it, and installs it root-owned. The gateway
  account cannot rewrite its own code.
- It points `current` at the release.
- It renders the platform's own unit template (`sandbox_confinement`), with
  three new variables: the gateway account as `User`, its runtime directory,
  and the workspace bind. Their defaults render the platform's unit
  byte-for-byte as before.
- It restarts the unit when the release or the unit changes.

The forced command passes the socket path to the launcher, so `connect`
does not depend on the login's `XDG_RUNTIME_DIR`. The read-backs check:
- the socket exists;
- `ssh <gateway>@<link address> connect` from the platform account exits 0.

Left for `lagrange-hosting-owns-its-gateway`:
- the deploy's gateway step switching remote gateways (here, a converge with
  `--tags gateway_release` after a deploy that moves ex_sandbox);
- `GATEWAY_WIRE` and its wire comparison (a mismatched remote gateway refuses
  `hello` and takes no placement);
- relaunching a remote gateway's sandboxes across a switch. A restart stops
  them, and D1 restarts them.

### D7. The pooler at the same socket path on the remote host

The gateway role (tag `gateway_db_relay`) runs `<product>-db-relay.service`
on the remote host: `socat` listening at `/run/<product>-db/.s.PGSQL.<port>`
(mode 0777, directory 0711, kept across restarts), forwarding to the platform
pooler at its link address and port. The pooler already listens there with
scram, and the wireguard role opens its port to the gateway peers.

Why a relay, not a database address chosen by placement:
- The credential file is written into the workspace once
  (`Credentials.ensure/1`), and the workspace is the same files on both hosts
  (D5). A sandbox placed locally, then remotely after an eviction, would keep
  whichever address it was given first.
- The gateway's read-only binds come from the client's `hello`, the same for
  every gateway (`config :ex_sandbox, :beam, extra_ro_binds`). A remote
  gateway cannot leave the socket directory out without a new ex_sandbox
  release, and `bwrap` refuses a missing bind source.
- A placement-dependent egress entry would add a host address to remote
  sandboxes' allowlists. The relay needs none.

The product's configuration does not change. The relay reaches only what any
account on the remote host already reaches over the link, and the pooler
still asks each sandbox's own credential.

## Risks / Trade-offs

- [The link drops] → the client reconnects every 500 ms through a new ssh;
  requests wait up to `:connect_wait_ms`; the heartbeat marks the gateway
  unavailable after three misses and its sandboxes restart through D1.
- [Readiness is kept per node in ETS] → one platform node today; a second
  node would open its own links.
- [Wire version] → the remote gateway release must speak the client's
  version, as the local one; a mismatch refuses `hello` and the gateway takes
  no placement.
- [`route_localnet`] → limited to the link interface and to the platform's
  link addresses by the nat rule.
- [The gateway host can read every tenant's workspace] → through its gateway
  account alone, under a root-only mount directory; equal to the platform
  gateway's reach. Its root is squashed to the platform account, never root.
- [The relay stops] → a remote sandbox's database calls fail until systemd
  restarts it (2 s); its directory stays, so running sandboxes keep the bind.
- [The NFS link drops] → `hard` mounts block the sandbox's file calls until
  it returns; a long outage looks like a hung sandbox, which the idle and
  heartbeat paths already stop.

## Migration Plan

1. Land this change; the pinned ex_sandbox keeps placement local.
2. Release ex_sandbox with routing (v1.13.0) and move the pins.
3. Converge the gateway role on gw1 (tags `gateway_account`,
   `gateway_workspace`, `gateway_db_relay`, `gateway_release` among the rest); its read-backs
   check the export, the mount, the socket and `connect`. Then readmit gw1.

Rollback: drain gw1; its sandboxes restart locally.
