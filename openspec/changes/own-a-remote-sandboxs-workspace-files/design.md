## Context

`place-sandboxes-on-a-remote-gateway-first` (archived 2026-11-27) shares the
platform's workspace root with a remote gateway over NFSv4 on the link
(its D5), with `all_squash` as the platform account. Its D5 left two things
"verified by eye, not on a host"; gw1 showed the second one wrong.
`return-a-workspace-to-the-platform-before-a-remote-start`
(`sandbox/FR-342`) gives a workspace back to the platform account before a
remote start; gw1 still failed with it in place.

## Evidence

- 2026-11-27, gw1 (drained for it): a sandbox's `File.cp` in its workspace
  answered `:einval`, its `.lagrange-db.env` (0600) was unreadable; files
  written from gw1 were owned by uid 110 on the platform host.
- Same day, both hosts: a tmpfs exported to gw1 without squash (a
  subdirectory of the squashed export inherits its squash, even with its
  own `fsid`), a sandbox simulated through `unshare --map-auto`, `setpriv`
  and `bwrap --uid 36876`: `File.cp` `:ok`, the env file read, a write to
  `.git/config` refused, new files owned by 36876 on the platform host.
  Removed after.
- Both hosts run kernel 6.8 with `nfs4_disable_idmapping=Y`: ids travel
  as numbers. The platform account and the gateway account hold subid
  `200000:65536` each.
- The tenants root is `751`, its tenant directories `755`: the gateway
  account reaches a workspace path as any uid, and binds it.

## Decisions

### D1. Each request as its own uid

The export is `rw,sync,no_subtree_check,sec=sys,root_squash,no_all_squash`.
With equal subid ranges a sandbox is the same host uid U on both hosts, so
what it writes on gw1 is U's on the platform host, as it is for a local
sandbox. Root on gw1 is nobody on the platform host. Accounts on gw1 in the
subid range would reach the matching workspaces; the role already refuses
another account in that range.

### D2. The hand-off on the platform host

`chown` over NFS needs the server's root, which no gw1 process has. The
ex_sandbox client (1.14.0) asks the default gateway, the platform host's,
to hand a workspace off (`:workspace`, `{:hand_off, sandbox}`) before it
sends provision, start or execute of a sandbox routed to another client.
The remote gateway skips its own under `workspace_handoff: :elsewhere`,
set by its unit's `EX_SANDBOX_WORKSPACE_HANDOFF=elsewhere`. A default
gateway older than 1.14.0 answers `unknown_verb`, so the platform host's
gateway is switched before gw1's export changes.

### D3. A refused hand-off is reported where it should have worked

The hand-off still tolerates `EPERM`, since an unprivileged gateway cannot
hand anything off, but logs an error when the process is root of a user
namespace that maps the uid.

### D4. Admission proves the hand-off

`Links.hello/2` runs `WorkspaceProbe` before the gateway counts as ready:
a probe workspace under the tenants root, handed off on the platform host,
a probe sandbox provisioned on the gateway, a `File.cp` and a read of a
0600 env file inside it, then destroyed and removed. A failure logs an
error, marks the gateway unavailable with `probe_failed` and closes its
link and client; `:readmit` runs it again. The gateway role's converge
writes a file through the mount as the first subid and reads its owner
back on the platform host.

## Risks / Trade-offs

- [`sandbox/FR-342`'s reverse hand-off still runs before a remote start] →
  it gives the entries to the platform account, and D2's hand-off then
  gives them to the sandbox, so a start ends as D1 needs. It costs one more
  pass over the tree and is removed in a later change.

- [The probe runs on every reconnect] → a few seconds per `hello`.
- [gw1's export changes before the platform host's gateway is switched] →
  remote sandboxes get no hand-off; the probe refuses the gateway. The
  migration orders it.

## Migration Plan

1. Release ex_sandbox 1.14.0 and move the pins.
2. Deploy the platform host, switching its gateway.
3. Converge gw1 (tags `gateway_workspace`, `gateway_release`).
4. Readmit gw1; the probe runs at its `hello`.

Rollback: drain gw1.
