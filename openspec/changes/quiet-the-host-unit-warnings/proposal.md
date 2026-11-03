## Why

Axonn's staging host logs two systemd warnings at every reload and boot. The fstab generator refuses to check `tenants.img`, `snapshots.img` and `sandboxes.img` because they are files, and the system manager ignores `Delegate=` on `axonn.slice` and `axonn-sandbox.slice` because a slice cannot delegate. Both come from the host roles, so every product host carries them.

## What Changes

- The storage role writes an image's fstab line with no fsck pass, as its own step before the mount, so a host with the old line is corrected without a remount.
- The confinement role's product and sandbox slices drop `Delegate=`.

## Non-Goals

- No change to which cgroup controllers a sandbox scope gets. They come from the user manager's delegation, as before.
- No change to the image sizes, mount options or the sandbox slice's memory limits.

## Capabilities

### New Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-006` gains a scenario that the units and fstab lines provisioning writes load without a warning.

## Impact

`packages/lagrange_host/priv/ansible/roles/storage/tasks/image.yml`, the confinement role's two system slice templates, and one task name in the `gateway` role of `lagrange_hosting`. A host takes both at its next converge.
