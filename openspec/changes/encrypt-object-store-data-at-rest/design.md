## Context

One Garage node per host serves every product's buckets on `127.0.0.1:9000`
(`packages/lagrange_host/priv/ansible/roles/objects/templates/garage.toml.j2:12`), as user `garage` with
`ReadWritePaths={{ lagrange_garage_home }}` (`packages/lagrange_host/priv/ansible/roles/objects/templates/garage.service.j2:13`).
Data blocks and the object index live under `lagrange_garage_home` (`/var/lib/garage`,
`packages/lagrange_host/priv/ansible/roles/objects/defaults/main.yml:5`). Secrets live in `lagrange_secrets_dir`; the
`escrow` role encrypts every file there to the age recipients of `.sops.yaml`
(`packages/lagrange_host/priv/ansible/roles/escrow/tasks/collect.yml:1`), and a restore refuses to generate a secret
that encrypts or keys stored data (`packages/lagrange_host/priv/ansible/roles/accounts/tasks/restore.yml:11`).

## Goals / Non-Goals

Goal: the live copy of every object on a host is unreadable without a key that is escrowed and that a restore brings
back. Non-Goals: see proposal.md.

## Decisions (a person picks one)

### D1. SSE-C through the product

The product generates a 256-bit key (a secret in `lagrange_secrets_dir`, escrowed, listed in
`lagrange_restore_required_secrets`) and sends `x-amz-server-side-encryption-customer-algorithm`, `-key` and `-key-MD5`
on every put, get and HEAD, and the `x-amz-copy-source-server-side-encryption-customer-*` triple on every copy.

- Probe: see `## Evidence` item 1.
- Cost: every product's storage adapter changes. A browser cannot upload or download through a presigned URL without
  being sent the key, so RESHER's presigned form uploads (`presign_form`) and any direct download link go through the
  application instead; that adds the object's bytes to the app's traffic. The `objects-sync` unit's rclone S3 remote
  needs `sse_customer_key` and friends. Rotating the key rewrites every object (a copy with the old and new key).
  Garage's metadata (bucket and key names, sizes, times) stays in the clear.
- Key custody: on the host, in `lagrange_secrets_dir` (root, 0600) and the release env the app reads; escrowed by
  `escrow`. Root on the host reads it, as it reads Garage's files.
- Recovery: a restore brings the key back from the escrow before the app starts; with the key lost, every object is
  lost (the `crypt:` backup holds plaintext under its own key, so a restore from backup still works, re-encrypting on
  upload).

### D2. Disk encryption of the data directory (recommended)

The role creates a LUKS2 volume (a dedicated block device when the host has one, else a file under `/var/lib`
sized by a role variable), opens it at boot through `/etc/crypttab` with a key file
`lagrange_secrets_dir/OBJECTS_VOLUME_KEY`, mounts it at `lagrange_garage_home` before `garage.service`
(`RequiresMountsFor=`), and asserts before starting Garage that `lagrange_garage_home` is on a `crypt` device.

- Probe: not needed; Garage sees a plain filesystem.
- Cost: role work in `objects` (cryptsetup, volume, crypttab, mount unit, read-back), a Molecule scenario that needs
  a loop device in the container, and a one-time migration per existing host (stop Garage, copy
  `/var/lib/garage` into the volume, swap, start: minutes of object-store downtime, data size bound). AES-NI makes the
  run-time cost small. No product changes; presigned uploads and downloads keep working; metadata is encrypted too.
- Key custody: the key file in `lagrange_secrets_dir`, escrowed by `escrow` like `RCLONE_CRYPT_PASSWORD`, and listed
  as irreplaceable so a converge never regenerates it. A key file on the root disk protects the data against a copy
  of the data volume or of `/var/lib/garage` without `lagrange_secrets_dir`, not against root on the running host
  or an image of the whole disk. A person who wants the latter can keep the key off the host and unlock by hand after
  each boot (`lagrange_objects_volume_unlock: manual`), at the price of no unattended reboot.
- Recovery: `cryptsetup luksHeaderBackup` into the escrow beside the key; a restore writes the key back from the
  escrow, opens the volume, or creates a new one and fills it from the `crypt:` backup.

### D3. Both

D2's coverage plus D1's protection against someone who holds the Garage data and its key file but not the product's
key. On a single host both keys sit in the same secrets directory, so D3 adds D1's cost for little.

### Recommendation

D2. It meets the intent of RESHER's SSE-S3 requirement (data at rest unreadable without a key the storage side
holds, as AWS SSE-S3 does), keeps every product unchanged including browser uploads, and encrypts the object index
too. D1's extra protection is real only when the product's key lives off the host, which nothing here provides.
RESHER then replaces its `s3_copy_encryption_tests` with a host check of FR-1577 (its change 235 task 2.1).

## Risks

- A lost key file and escrow loses every live object; the `crypt:` backup is the fallback, under its own escrowed
  passphrase.
- A host whose volume does not open at boot has no object store; the read-back and Garage's `RequiresMountsFor=`
  make that a failed unit, not a Garage that silently writes to the bare mount point.

## Evidence

1. SSE-C probe of the kit Garage on 178 (lane kitobj-1127): PENDING.
2. SSE-S3: Garage accepts `x-amz-server-side-encryption: AES256` on put and copy and HEAD answers without it
   (RESHER lane rsgarage-1127, probe3, `left: nil, right: ["AES256"]`); the kitobj-1127 probe repeats it: PENDING.
3. Off-host copies: `objects-sync` writes into `crypt:` (`packages/lagrange_host/priv/ansible/roles/backups/templates/product-objects-sync.j2:10`).
