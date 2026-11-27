## Why

A product's objects sit on the host unencrypted. The `objects` role of `lagrange_host` runs one Garage v2.4.1 node
(`services.env:11`) whose blocks go to `data_dir = "{{ lagrange_garage_home }}/data"` and whose object index goes to
`metadata_dir` (`packages/lagrange_host/priv/ansible/roles/objects/templates/garage.toml.j2:2` and `:3`), plain
directories the role creates (`packages/lagrange_host/priv/ansible/roles/objects/tasks/host.yml:51` to `:61`). The S3
API listens on loopback only (`packages/lagrange_host/priv/ansible/roles/objects/templates/garage.toml.j2:12`).

RESHER asks for server-side encryption on every write (`x-amz-server-side-encryption: AES256`, its archived change 07
task 9.23). Garage accepts that header and ignores it: HEAD answers without it, so RESHER's two
`s3_copy_encryption_tests` fail and the files are stored in the clear (RESHER lane rsgarage-1127, finding 2). Copies
that leave the host are already encrypted: the `objects-sync` backup unit syncs each bucket into an rclone `crypt:`
remote (`packages/lagrange_host/priv/ansible/roles/backups/defaults/main.yml:52`,
`packages/lagrange_host/priv/ansible/roles/backups/templates/product-objects-sync.j2:10`) whose password is escrowed as
a secret that "encrypts copies" (`packages/lagrange_host/priv/ansible/roles/backups/defaults/main.yml:77`). The gap is
the live copy on the host's disk.

## What Changes

A person picks one of three options (design.md D1 to D3); this draft recommends D2.

- **D1, SSE-C through the product.** The product keeps a 256-bit key and sends it with every put, copy, get and HEAD.
  The pinned Garage v2.4.1 honours SSE-C on put, get, HEAD and copy (design.md `## Evidence` item 1).
- **D2, disk encryption of the data directory (recommended).** The role puts `lagrange_garage_home` on a LUKS2
  volume opened at boot with a key file from the host's secrets, escrowed like the backup passphrases. Transparent to
  every product, including browser uploads and downloads through presigned URLs.
- **D3, both.**
- **`deployment/FR-1577`** (written for D2): Garage's data and metadata directories SHALL be on an encrypted volume
  whose key is escrowed, and the role SHALL refuse to start Garage on a plain directory.

No role is edited by this draft.

## Consumers

- RESHER: `lib/resher/files/storage/s3.ex` sends `x-amz-server-side-encryption: AES256` on put and copy, which Garage ignores; with D2 its files are encrypted on disk with no code change.
- Any product on a host with the `objects` role: its buckets share the one Garage home, so D2 covers every product at once.

Cost: role work in `objects`, one host secret, a Molecule scenario and a one-time migration per host (design.md D2).
Escape hatch: `lagrange_objects_volume_unlock: manual` keeps the key off the host, and a product that needs a key of
its own can still add SSE-C (D1), which the pinned Garage honours.

## Non-Goals

- RESHER's side: dropping or keeping its SSE-S3 header and replacing its `s3_copy_encryption_tests` (its change 235
  task 2.1, a person's decision).
- Encrypting Postgres or the tenant files; the same D2 machinery could carry them later.
- Garage's own SSE-S3: Garage v2.4.1 has none (Evidence item 2).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1577`.

## Impact

- Package `lagrange_host`, once a person picks: the `objects` role (tasks, templates, defaults), the `accounts`
  secrets list for the volume key, the `escrow` role's collected secrets, and a Molecule scenario for the encrypted
  volume. With D1 also each product's storage adapter and the `backups` role's rclone S3 remote
  (`sse_customer_key`).
- Its SSE-C evidence is the kit test that `give-a-product-the-kit-object-store` adds; nothing here waits on it.
