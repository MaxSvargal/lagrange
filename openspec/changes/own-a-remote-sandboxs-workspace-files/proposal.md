## Why

The remote gateway gw1 was drained on 2026-11-27: a sandbox placed there
could not use its workspace. The platform host exports the tenants root to
gw1 with `all_squash` as the platform account (uid 110), so every write
from gw1 lands as uid 110, which a sandbox's user namespace does not map.
`File.cp` answered `:einval` and the sandbox could not read its 0600 env
file. The hand-off's `EPERM` was swallowed, so nothing reported it, and no
admission step checked that a sandbox on the gateway owns its files. Under
the same export a tenant could write `.git/config`, which the hand-off keeps
from it, because the server checked every request as the owner (design.md,
`## Evidence`).

## What Changes

- The export squashes root alone (`root_squash,no_all_squash`); a request
  acts as the uid that made it. The subid ranges are already equal, so a
  sandbox is the same uid on both hosts.
- The hand-off of a remote sandbox's workspace runs on the platform host,
  where `chown` works: ex_sandbox 1.14.0's client asks the default gateway
  (`:workspace` verb) and the remote gateway skips its own
  (`EX_SANDBOX_WORKSPACE_HANDOFF=elsewhere` in its unit).
- A remote gateway takes no placement until a probe sandbox on it copies a
  file with `File.cp/2` and reads a 0600 env file; a failure marks it
  unavailable with `probe_failed`.
- ex_sandbox logs a hand-off refused where the gateway maps the uid.

## Impact

- `packages/lagrange_hosting`: `Beam.Links`, a new `Beam.WorkspaceProbe`,
  the gateway role's `workspace.yml`, the gateway unit template.
- ex_sandbox pinned at v1.14.0.
- `sandbox/FR-339` changes its export sentence; `sandbox/FR-345` is added.
