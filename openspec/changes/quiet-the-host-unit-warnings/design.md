## Decisions

The fstab line and the mount are two `ansible.posix.mount` tasks, `present` then `mounted`. With one `mounted` task, a changed line on a host that already mounts the image makes the module remount it, and if the remount fails it unmounts and mounts a filesystem the product is using. Written first, the line already matches when the `mounted` task runs, so that task only mounts an image that is not mounted.

No fsck pass is set, which is the module's default of 0. systemd's generator checks a device and refuses a regular file, and an ext4 image that a check never touched is what the host has run on since the images were added.

`Delegate=` leaves the slices. systemd parses it only for a service or a scope, so it was ignored on every host and removing it changes no controller. The sandbox scopes live in the serve account's user manager, under `user@<uid>.service`, whose own `Delegate=` gives that manager its controllers. The confinement read-back that the sandbox slice has the memory controller stays and still guards that.

## Reuse

- `ansible.posix.mount` `state: present`: adopted; it edits an fstab line in place, which is what an existing host needs.
- `ansible.builtin.lineinfile` on `/etc/fstab`: not adopted; it would restate the line format the mount module already owns.
- `LagrangeHost.Tools.ensure_dir/4`: adopted in the fstab test, to install the pinned collections the way Molecule does.
- `priv/bin/render.sh`: adopted in the slice test to render the templates with the pinned ansible-core.

## Alternatives

Delegating on the sandbox scopes instead was rejected: `ExSandbox`'s launcher refuses an extra `Delegate=yes` property, and nothing in `ExSandbox` writes a cgroup of its own.
