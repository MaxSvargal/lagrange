## Why

Axonn's staging tenant served "Waking up" for days. Its lock moved
`ash_sql` from 0.7.6 to 0.8.4, and every start since stopped on
`the dependency does not match the requirement ... got "0.7.6"`. The
start merged the prebuilt dependency set into the workspace file by file.
The refresh had deleted `ash_sql`'s compile manifest, so the merge put the
prebuilt manifest, which names the new lock, beside the workspace's old
`ebin`. Mix trusts a manifest that matches the lock, reads the old
version, and refuses to go on without rebuilding.

## What Changes

- `Schema.prewarm_command/0` copies each prebuilt dependency and each
  prebuilt build directory whole, and only where the workspace has none.
- The same command deletes a build's manifest when it equals the prebuilt
  one while the build's version differs, so a workspace an older start
  already merged rebuilds that dependency.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-302`.

## Non-Goals

- No change to `MixCommand`'s manifest save and restore around
  `mix deps.get`.
- No change to how a publish candidate takes the development build
  (`Publish.Phases.from_development`).

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/schema.ex` changes one
shell command. `MaterializedApp`'s start and slot scripts and
`Schema.prewarm/2` run it, and none of them change.

## Consumers

- Axonn: its tenant sandboxes start through `MaterializedApp`, and the
  staging tenant's workspace heals at its next start.
- Reelsberry: the same start path, once it hosts tenants.

Cost: one shell loop per start over the workspace's build manifests.
Escape hatch: deleting a workspace's `_build` forces a full rebuild.
