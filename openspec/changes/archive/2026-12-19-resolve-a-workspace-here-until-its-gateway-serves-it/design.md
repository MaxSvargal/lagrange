## Context

A home on a remote gateway resolves to `Lagrange.Storage.Backend.Gateway`
over the gateway's `connect workspace` link. The pinned launcher refuses
that target, so every workspace request for such a home fails, while the
files stay on the platform host where an NFS-shared gateway reads them.

## Goals / Non-Goals

**Goals:**
- A sandbox homed on a remote gateway starts with its workspace whenever
  that gateway reaches it, over NFS or over its workspace service.

**Non-Goals:**
- The launcher's `connect workspace` target (ex_sandbox's own change).
- Restarting dead sandboxes from the cold start or the reconciler: a
  restart without the workspace fails the same way.

## Decisions

- The gateway's `hello` sends one `lstat` through the workspace link and
  records the answer in the `Links` table; `WorkspaceHomes.home/1` reads
  it. An unreachable service resolves the home to this host.

## Risks / Trade-offs

- A service that dies after `hello` stays recorded as answering until
  the next `hello`; requests then fail as before this change.

## Forward review

### Related changes

`keep-a-sandboxs-workspace-on-its-gateway` (task 4.4, D10, D11): this
change keeps its D10 promise until D11's launcher target ships.
`move-tenant-data-to-its-sandbox-gateway` and
`own-a-remote-sandboxs-workspace-files` build on the same homes and
stay unchanged.

### Options

Two-way door: an ets flag and a guard in `home/1`; reverting restores
the base behaviour with no stored data to migrate.

### Load and time budget

One request over a unix socket per gateway `hello`, bounded by the
backend's call timeout; one ets lookup per home resolution.

### Complexity

O(1) per resolution; O(gateways) requests per platform start.

### Resource bounds

No new process, file or connection: the request uses the existing
workspace link, and one ets row per remote gateway.

### Recursion and re-entry

`hello` runs once per client connect; a repeated `hello` overwrites the
row.

### Failure and degraded mode

Without the service, sandboxes reach their workspace on this host as
before task 4.4; a gateway with neither NFS nor the service still fails
its `sandbox/FR-345` probe and takes no placement.

### Security and tenancy

n/a: no new trust boundary; the workspace paths and the backend are the
ones already in use.

### Public interface

`Links.workspace_service?/1` is new and internal; `WorkspaceHomes.home/1`
keeps its contract.

### Observability

A warning on `hello` names a gateway with no workspace service; the
`opens without its workspace` warning stops for NFS-shared gateways.

### Second and third step

Once a launcher serves `connect workspace`, its gateway's homes resolve
remotely on its next `hello` with no migration.
