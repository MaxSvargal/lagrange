## Why

Published sites on a remote gateway answered 503 for hours on the
production host (2026-12-07 19:37 UTC onward). Every start of their
sandbox logged `opens without its workspace ... {:workspace_unreachable,
:closed}`, the gateway's launcher logged `refused: connect takes no
arguments`, the start recorded `nothing_to_start`, and the edge's dial to
the sandbox was reset: the application had no files to run
(`packages/lagrange_hosting/lib/lagrange/hosting/provision.ex:148-160`).

Since `keep-a-sandboxs-workspace-on-its-gateway` task 4.4, placement
claims a home on the gateway a workspace first starts on
(`sandbox/FR-1558`), and `Lagrange.Hosting.Beam.WorkspaceHomes.home/1`
resolves any home on a remote gateway to `Lagrange.Storage.Backend.Gateway`
over the `connect workspace` link
(`packages/lagrange_hosting/lib/lagrange/hosting/beam/workspace_homes.ex:22-30` before
this change). No released ex_sandbox launcher has that
target yet (design D11 puts it in ex_sandbox's own change), so every
request to such a home fails, while the files sit on the platform host and
the NFS-shared gateway sees them. Design D10 requires the NFS-shared
placements to keep working until the move empties them.

## What Changes

- On a gateway's `hello`, `Lagrange.Hosting.Beam.Links` sends one request
  through its workspace link and records whether the service answered
  (`Links.workspace_service?/1`).
- `WorkspaceHomes.home/1` resolves a home on a remote gateway to that
  gateway only while its workspace service answers; otherwise the
  workspace resolves to this host, as it did before task 4.4. Home rows
  and placement are unchanged, so a gateway that gains the service later
  serves its homes with no migration.

## Consumers

- Lagrange: `packages/lagrange_hosting/lib/lagrange/hosting/beam/links.ex`,
  `packages/lagrange_hosting/lib/lagrange/hosting/beam/workspace_homes.ex`.
- Products: none change; a stuck site recovers on its sandbox's next
  start after the deploy.

Cost: one request over the workspace link per gateway `hello`.
Escape hatch: none needed.

## Impact

Sites on an NFS-shared gateway start with their workspace again. A remote
gateway with neither NFS nor a workspace service still fails its
`sandbox/FR-345` probe and takes no placement, as before.
