## Context

The reading of 2026-11-13 is in the proposal. Three more facts shape the
design. A guest uses the owner's platform cluster alone
(`deployment/FR-204`), so pgBackRest and the physical drill already hold
its database. A guest's tenant root is `/var/lib/<guest>/tenants`, the
path the multi form of `product-files-snapshot.j2` already builds for a
listed product. The owner's play knows each guest's row, because
`lagrange_host_rows` combines products and guests.

## Decisions

**D1. One list: the products this host serves.** `defaults/main.yml`
gains `lagrange_backup_served: "{{ lagrange_host_products + lagrange_host_guests }}"`,
and the four lists above read it. `lagrange_backup_object_buckets` keeps
its first element (the owner's bucket) and takes `<name>-assets` for every
other name, as it does for owner-side rows. A guest whose assets bucket
is not `<name>-assets` sets `assets_bucket` on its row; the key is read
where the bucket name is built, and a bucket the owner's Garage does not
hold fails the objects sync naming the guest.

**D2. A guest's files and dumps are the owner's, tagged.** The snapshot
runs once per name with `--tag <name>` (the form `deployment/FR-363`
introduces) and the dump loop takes every served name. The prune and
restore read the same list. A host with no guest renders the bytes it
renders after `FR-363`.

**D3. The drill grades coverage.** `product-restore-drill.j2` gains a
`coverage` step after the restores: for each served name it asserts a
dump file newer than 26 hours, a restored files tree when the root
exists on the host, a sampled assets object when the bucket holds any,
and `<name>_prod` present in the restored cluster. A missing piece
fails the drill, naming the guest and the piece, and the result goes
into `last.json` under `coverage.<name>`. Rejected alternative: a
separate coverage timer; the drill already restores everything it would
need to check, and a second schedule would let the two disagree.

**D4. Converge shows the gap early.** `mix host.converge` prints one line
per guest, "covered: dump, files (root present), assets (bucket)" or the
missing pieces, before Ansible starts. It never refuses: a guest that
has not deployed yet has no root, and the drill passes it with a stated
skip (`deployment/FR-366/S4`).

Enforcement: `deployment/FR-366/S1` to `S3` and `S5` render the role's
templates in `packages/lagrange_host/test/backups_guest_coverage_test.exs`
(async, through `priv/bin/render.sh`); `S4` and `S6` run in the `backups`
Molecule scenario from
`packages/lagrange_host/test/backups_guest_coverage_molecule_test.exs`
under `:integration_docker`.

### Reuse record

- `deployment/FR-363`'s per-product tag and per-product loops: reused,
  hence the dependency.
- `priv/bin/render.sh` and the render pattern of
  `backups_schedule_test.exs`: reused.
- `lagrange_host_rows` in `host_context`: the existing union of products
  and guests; not reused here because it adds epmd and slot fields the
  backups role does not need.
- The drill's `check_workspaces` and `last.json`: extended.

## Risks / Trade-offs

- [`harden-the-shared-host` section 5 edits the same templates] -> this
  change lands first or second without conflict only if the order is set:
  `depends_on` names `let-a-product-set-its-backup-retention-and-drill`;
  the order against `harden-the-shared-host` is a decision for a person
  (Open Questions).
- [The owner's restic and crypt now hold a guest's data under the
  owner's keys] -> the guest's own form (harden 5.x) keeps separate keys
  for its generations; the owner's copy is the owner's machine backup,
  and the owner already holds the cluster that contains the guest's
  database.
- [The drill takes longer with each guest] -> the files restore is
  per snapshot, and the assets sample is a fixed count per bucket.

## Migration Plan

Lagrange first; the first converge after the change snapshots each
guest's root and dumps its database; the next drill reports `coverage`.
Rollback: empty `lagrange_host_guests` is not a rollback; revert the
change, and the tagged snapshots stay readable.

## Open Questions

- Order against `harden-the-shared-host` task 5.2 and 5.3, which also
  touch the files snapshot and prune. Recommendation: this change first;
  harden's guest form then adds generations on top of a snapshot that
  already tags per product.
