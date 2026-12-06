## Why

The owner, 2026-12-06 (translated):

> Let's move all tenant data into garage on the sandbox server? Let them
> use it locally there. The production server keeps the garage of the
> platform itself, Axonn, Reelsberry.

> I agree with all the proposals, take them all into specs and
> implementation.

On moving the tenants image to XFS with reflink:

> Let's do it, even right now.

On a bigger production disk:

> Let's move the tenants' garage to the server with the sandboxes.

The production host 130 has 1.7G free of 119G. Its tenants image holds 32G
of tenant workspaces, and each workspace holds a root `_build` and two
release slots that each hold a full `_build` and `_release`, filled by plain
`cp -a` (`packages/lagrange_hosting/lib/lagrange/hosting/publish/candidate.ex:148`).
Sandboxes already run on a remote gateway, which reaches those
workspaces over NFS
(`packages/lagrange_hosting/priv/ansible/roles/gateway/tasks/main.yml:80`). `keep-a-sandboxs-workspace-on-its-gateway` gives each
workspace a home gateway; it moves files, not tenants, and leaves object
storage, slot copies and the end state of the production host open. This
change finishes the move: a tenant's workspaces, release slots and objects
live on the gateway that runs its sandboxes, production keeps only the
platform's own data, and slot copies stop costing full copies.

## What Changes

- A remote gateway's workspace volume is XFS with `reflink=1`, made and
  read back by the gateway role (`sandbox/FR-1579`). Shippable alone.
- Slot seeds and the published build copy clone with
  `cp -a --reflink=auto`, falling back to a plain copy
  (`sandbox/FR-1580`). Shippable alone, with the volume.
- A tenant has one home gateway, recorded once on the platform. Every
  workspace, release slot and object of the tenant lives there. A new
  tenant is homed on the eligible gateway with the most free volume space
  (`sandbox/FR-1581`). **BREAKING** for `Lagrange.Hosting.Beam.WorkspaceHome`:
  a tenant record replaces the per-workspace one.
- The gateway runs its own Garage for the tenants it homes. A tenant's
  objects are read and written there, by the platform and by the tenant's
  sandboxes, under a key that reaches only that tenant's bucket. Production
  keeps the platform's and the products' own objects and the backups
  (`sandbox/FR-1582`).
- A tenant moves whole with one operator command: copy while the tenant
  works, then in the nightly low-traffic window (or at once when the
  operator forces it) verify checksums and counts and switch; keep the old
  copy read-only for 3 days and until a backup of the new home is
  verified, then delete it. Each step is recorded per tenant and
  resumable (`sandbox/FR-1583`).
- Tenant data at a home is backed up into the repository on the platform
  host, files and objects both, never only on the gateway that holds them.
  Workspace backups leave out what can be rebuilt (`_build`, `deps`, each
  slot's `_build`) and keep the sources and `_release`
  (`sandbox/FR-1584`).
- A tenant whose home is down or full fails closed: no read of the old
  copy, no write to another host, the person sees waiting or unavailable,
  never another tenant's data (`sandbox/FR-1585`).

## Non-Goals

- Reformatting the production host's tenants image to XFS. 130 cannot hold
  a second copy of 32G; its tenant data leaves through the move instead.
- Moving the tenants Postgres cluster. Tenant databases stay on the
  platform host, reached from the gateway through the pooler relay.
- Moving the studio, the platform's database, the agent credentials or
  the restic repository off the platform host.
- Serving published sites from the gateway's own edge. Caddy on the
  platform host stays the only public edge (`sandbox/FR-338`).
- Live migration of a running sandbox. A tenant is stopped only for the
  final pass of its move.
- Axonn's adoption (inventory, converge, the move of its tenants). That is
  a follow-up Axonn task.

Assumption, within the clarification budget: one sandbox gateway takes
homes at first (`axonn-gw2`, 199.68.197.115); more are added by marking
them eligible.

Product decisions of 2026-12-06 (design.md, Product decisions, P1 to P6):
"tenant data" is every workspace of a tenant and every object under a
tenant's prefix, studio uploads included, or in a bucket a tenant's
application owns; a new tenant with no eligible gateway starts on
production and moves later; the tenants Postgres cluster stays; the old
copy goes after 3 days and a verified backup; the final pass runs in a
nightly window; backups leave out rebuildable trees.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-1579` to `sandbox/FR-1585`.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Beam.TenantHome` and
  `Lagrange.Hosting.Beam.TenantMove` (new), `Lagrange.Hosting.Beam.Gateway`
  (`takes_homes`), `Lagrange.Hosting.Beam.WorkspaceHome` (removed),
  `Lagrange.Hosting.Beam.WorkspaceHomes` (reads the tenant's home),
  `Lagrange.Hosting.Beam.Placements`, `Lagrange.Hosting.Beam.WorkspaceMove`,
  `Lagrange.Hosting.Publish.Candidate`, `Lagrange.Hosting.Publish.Phases`,
  `Lagrange.Hosting.MaterializedApp`, a `mix lagrange.hosting.tenant.move`
  task, the gateway role (volume, Garage, its port to sandboxes).
- `lagrange_storage`: `Lagrange.Storage.Objects` resolves its endpoint and
  key per tenant.
- `lagrange_host`: the `objects` role on a gateway, the `backups` role's
  objects sync on a gateway.
- Hosts: each eligible gateway gets an XFS workspace volume and a Garage on
  its own LUKS volume; the production host's tenants image empties.

## Consumers

- Axonn: `deps/lagrange/packages/lagrange_hosting/lib/lagrange/hosting/publish/candidate.ex`
  seeds every Axonn publish today, and `apps/axonn/lib/axonn/studio/workspace.ex`
  reads workspaces that `axonn-gw1` reaches over NFS.
- Reelsberry: its sandboxes run on the same gateways and keep their tenant
  data under the same rules.

Cost: two Ash resources in `lagrange_hosting` (replacing one), one Gateway
attribute, a per-tenant endpoint in `Lagrange.Storage.Objects`, one mix task,
and role changes in `lagrange_hosting` and `lagrange_host`.
Escape hatch: a product that marks no gateway `takes_homes` keeps every
tenant on the platform host, today's layout; the seed's fallback copy makes
the reflink flag harmless on any filesystem.
