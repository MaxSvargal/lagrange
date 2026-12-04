## Why

The converge of 130.17.17.61 failed on 2026-11-24 at the `access` read-back with
`sshd -T does not report 'permitrootlogin no'` (measured on that host). sshd
keeps the first value it reads for a keyword. On that host
`/etc/ssh/sshd_config` line 3 held `PermitRootLogin prohibit-password` before
its `Include /etc/ssh/sshd_config.d/*.conf` on line 15, so it beat the role's
drop-in `00-lagrange-loop-hardening.conf` (`PermitRootLogin no`).
`/etc/ssh/sshd_config.d/10-resher.conf` also set `prohibit-password`, and
`sshd_config` line 45 set `yes`. The orchestrator fixed the host by hand
(backup, commented lines, `sshd -t`, reload).

The role only wins when it is read first, and it relies on that by file name:
`packages/lagrange_host/priv/ansible/roles/access/templates/00-product-hardening.conf.j2:1-6`
says a `00-` name beats a later drop-in, and
`packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml:15-27` copies
the drop-in and removes only the one file it knows, `50-cloud-init.conf`. A
line in the main file before the `Include`, or in another drop-in, is never
looked at, so the converge can only fail at the read-back
(`packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml:56-63`) and a
person edits the host. The same fix, made in the role, must not lock a host
out: `openspec/specs/host-hardening/spec.md:166-171` (`deployment/FR-013`)
requires a working replacement login before root login goes, and the role's
only guard is the `lagrange_admin_verified` flag
(`packages/lagrange_host/priv/ansible/roles/access/defaults/main.yml:1`), which
the bootstrap sets and the converge cannot re-check.

## What Changes

- **The hardened values win wherever another file sets them.** Before the
  drop-in is copied, the `access` role comments out each keyword of
  `lagrange_sshd_effective` in `/etc/ssh/sshd_config` (above its first
  `Match`) and in every other `/etc/ssh/sshd_config.d/*.conf`, keeps a dated
  backup of each file it changes, has `sshd -t` validate each edit before it
  is written, and reloads once. The read-back stays as the proof.
- **The role refuses to start without a way back in.** It stops with a message
  naming the reason, before it edits any file, when no non-root account in a
  sudo group holds an authorized key.

## Non-Goals

- Keywords of `00-product-hardening.conf` outside `lagrange_sshd_effective`
  (`AuthenticationMethods`, `MaxAuthTries` and the others). They join the
  edit by being added to `lagrange_sshd_effective`, which also adds them to
  the read-back.
- Editing a host, running a converge, or approving this change.
- Moving the `Include` line or rewriting the distribution's `sshd_config`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-hardening`: adds `deployment/FR-572` and `deployment/FR-573`, which
  carry out `deployment/FR-013` on a host whose other sshd files set the same
  keywords.

## Impact

- `packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml`,
  `defaults/main.yml`: the guard, the edit, new path defaults.
- `packages/lagrange_host/test/access_sshd_first_value_test.exs`: the tests of
  both requirements.
- Hosts converged with a loop play: the next converge edits their sshd files
  once, then changes nothing.

## Consumers

- Loop hosts converged by `mix host.converge` (the orchestrator's loop host
  and each Lagrange loop host) and product hosts that run the `access` role
  (RESHER, Axonn). Cost: on the first converge, one dated backup per edited
  file and one reload. Escape hatch: a host sets `lagrange_admin_verified`
  false, or runs a converge without the `sshd` tag, and the role edits
  nothing.
