## Why

The dev server `130.17.17.61` was made workable by hand while the platform lacked a role: a hand-made bwrap AppArmor profile at `/etc/apparmor.d/bwrap`, apt-installed `socat` and `docker-buildx-plugin`, and a hand-installed `phx_new` archive. The change `converge-a-loop-host-in-one-command` (on the `lane/loop-host` branch, not yet on `main`) adds roles that own each of them (its tasks 0.1, 4.5 and 5.2). Until a converge replaces the hand versions and removes them, the host holds two owners of the same file, and a later converge may fight the hand file. Every host step goes through the platform's roles, and a hand stopgap gets its role change in the same turn.

## What Changes

- After the loop-host change lands, one attended converge of `130.17.17.61` replaces each hand stopgap with the role's own result and removes the hand copy.
- The probe rows of that change (`socat`, `docker buildx`, `phx_new` per account) read green on the host after the converge.
- The hand files are listed in the tasks so none stays behind.

## Non-Goals

- New roles. Those are `converge-a-loop-host-in-one-command`'s.
- Other hosts. Only the dev server has the stopgaps.
- Removing a package the role also installs.

## Impact

- The dev server, by `mix host.converge --host loop`; no repository code. If the loop-host change is not yet on `main` when this is picked up, these tasks fold into it as a final section.
- Capability: `deployment`.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/confinement` and `loop_host`, which own the profile and tools after the converge.
  Cost: one converge window on the dev server.
  Escape hatch: `--check` first, and the hand profile is kept in the converge's backup until the probe is green.
- The two loop accounts `dev1` and `dev2`, whose rootless sandboxes depend on the profile.
  Cost: a brief unconfined window if the role's profile fails to load.
  Escape hatch: the role reads back the profile and rolls back to the hand file on a failed load.
