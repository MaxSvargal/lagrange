## Why

The operator, 2026-12-02, on adding the host 199.68.197.115 for user
sandboxes:

> Connect the new server for user sandboxes to Axonn. All sandboxes move
> there from the prod server together with all files. That frees space on
> prod. 217 stays the development server.

And, on the first plan, which kept the workspaces on the platform host and
shared them over NFS:

> What is the problem? On the new server we run only the sandbox service.
> The production server holds the studio (and the agents for now) and just
> forwards requests there; why count latency here at all? If agents need to
> run locally on the sandboxes, we can set up a claude account there too (or
> move the agent harness from prod to the sandbox server). Object storage for
> users can be moved too.

Today every workspace lives on the platform host at
`/var/lib/<product>/tenants`, and a remote gateway reaches it over NFS on the
private link (`sandbox/FR-339`,
the gateway role `packages/lagrange_hosting/priv/ansible/roles/gateway/tasks/main.yml:1`, which ran `workspace.yml` until this change removed it in b6ce661c28). That design holds only while the link is
local: Axonn's first remote gateway answers in 0.3 ms. The new host answers in
47 ms. A cold start of a Phoenix sandbox opens about 12,500 files and loads
7,500 `.beam` files from its workspace; over NFS that costs several metadata
round trips per file, so a start that takes seconds now would take minutes.
The platform host is also the only place for every workspace's bytes (28.7 GB
in Axonn), and the operator wants that space back.

The fix is to put each workspace on the host that runs it. The gateway that
runs a sandbox owns its workspace on its own disk. The platform reaches the
files through that gateway in few, coarse requests, and the work that reads
many files (the agent harness, the build, the tests, the release) runs on the
gateway next to them.

## What Changes

- Each workspace has one home gateway, recorded on the platform. Its files
  live on that gateway's local disk at the same path they have today. The
  platform host's own gateway is a home like any other
  (`sandbox/FR-1558`).
- A sandbox is placed on the gateway that holds its workspace. A new
  workspace gets its home where the sandbox is first placed
  (`sandbox/FR-337`, modified).
- The platform reads and writes a remote workspace through its home gateway,
  over the link the gateway client already uses. Each request is one round
  trip, and a tree read is one request, not one per file
  (`sandbox/FR-1559`).
- The agent harness, the build steps and the release build run on the home
  gateway, in the gateway's confinement, and stream their output back to the
  platform (`sandbox/FR-1560`).
- A workspace moves between gateways only while its sandbox is stopped. It is
  copied, verified by a manifest, and only then gets its new home. The old
  copy stays until the operator removes it (`sandbox/FR-1561`).
- Each gateway backs up the workspaces it holds to the product's backup
  repository (`sandbox/FR-1562`).
- The studio sees file changes in a remote workspace as it sees local ones
  (`sandbox/FR-1563`).
- A gateway converges on a fresh Ubuntu host in one run. Six defects that
  stopped the first converge of 199.68.197.115 are fixed (`sandbox/FR-1564`).
- A remote gateway no longer mounts the platform's workspace
  (`sandbox/FR-339`, modified). The workspace reclaim helper goes, because no
  workspace is shared between two accounts any more (`sandbox/FR-342`,
  removed).

## Non-Goals

- Moving Garage. Its plan is separate. Garage's layout and rebalance move its
  data, and the `axonn-backups` bucket needs the owner's sign-off.
- Serving published sites from the gateway's edge. The platform keeps
  routing site traffic to the sandbox's link address (`sandbox/FR-338`).
- Moving the platform's database, the studio or the model credentials off
  the platform host. A gateway gets a credential per launch and never stores
  it.
- Moving a busy sandbox. Only stopped or idle ones move; a person never sees
  their running preview stop for a move.
- Erlang distribution between the platform and a gateway (design D2).
- Removing the platform host's copies after a move. That deletes production
  data and stays the operator's act.

Assumptions, within the clarification budget:

1. The platform host keeps a local gateway and may still be a home, for small
   products and for rollback.
2. A home gateway's disk is a quota'd loop image, as the sandboxes' storage
   is today, sized in the inventory (`lagrange_tenants_size_gb`).
3. The product's restic repository and passphrase are reachable from each
   gateway over the link. Garage listens on the link address, or the backup
   goes through the platform host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-1558` to `sandbox/FR-1564`, modifies
  `sandbox/FR-337` and `sandbox/FR-339`, and removes `sandbox/FR-342`.

## Impact

- `lagrange_storage`: `Lagrange.Storage.Filesystem`,
  `Lagrange.Storage.Repository.git/3` and `Lagrange.Storage.Workspace.Session`
  resolve a workspace to a local or a gateway backend.
- `lagrange_engine` and `lagrange_model_access`: the engine `:workspace` port
  and `Lagrange.ModelAccess.CLI.Launch` launch on the home gateway.
- `lagrange_hosting`: a new resource for the workspace's home, placement by
  home, the workspace service on the gateway, the move, and the gateway role
  (no NFS mount, local tenants image, backup timer, the fresh-host fixes).
- `lagrange_host`: the `base`, `confinement` and `toolchain` role fixes, and
  the backup templates for a gateway.
- Products: every direct `File`/`System.cmd` call on a workspace path moves
  onto the storage seam. In Axonn that is about 60 call sites; the table is in
  design D3. A precommit step keeps new ones out.
- Hosts: the NFS export on the platform host and the NFS mount on each
  gateway go away at the end of the move.

## Consumers

- Axonn: `apps/axonn/lib/axonn/studio/workspace.ex` reads workspace trees
  today, and `deps/lagrange/packages/lagrange_hosting/priv/ansible/roles/gateway/tasks/workspace.yml`
  shares them with `axonn-gw1`.
- Reelsberry: its sandboxes run on the same gateways as Axonn's and need the
  same home and move rules.

Cost: one Ash resource (`Lagrange.Hosting.Beam.WorkspaceHome`), one
backend behaviour with two implementations in `lagrange_storage`, a small set
of workspace verbs on the gateway, the move task, and role changes.
Escape hatch: a product that keeps every workspace on the platform host sets
no remote home; the local backend is today's code path.
