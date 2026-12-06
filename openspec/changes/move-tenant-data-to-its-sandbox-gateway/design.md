## Context

See proposal.md, Why. The state this design starts from:

Measured on the production host 130 (`axonn-prod`, 130.17.18.224, link
10.77.0.1), 2026-12-06:

| | value |
|---|---|
| disk | 119G, 1.7G free |
| `/var/lib/axonn/tenants` | ext4 loop image `tenants.img`, 40G, 32G used |
| layout | `<tenant>/workspaces/<project>`: git checkout, `deps`, root `_build` (dev, test), `.slots/a` and `.slots/b` (`Lagrange.Hosting.Slots`), each slot a full `_build` (dev, test, published) and `_release` |
| slot fill | `cp -a` (`Lagrange.Hosting.Publish.Candidate.seed_script/3`) |
| largest tenant | 126 workspaces, 11G |
| `/var/lib/garage` | 36G; which buckets are whose is not measured |
| `sandboxes.img` | 20G, 491M used |

Gateways (`gateway` group of a product's inventory; Axonn's on `main`):

| host | role today |
|---|---|
| `axonn-gw1`, 217.194.148.240, link 10.77.0.2 | remote gateway, also the loop and CI host; reaches workspaces on 130 over NFS (`gateway/tasks/workspace.yml`) |
| `axonn-gw2`, 199.68.197.115 | the sandbox server of `keep-a-sandboxs-workspace-on-its-gateway`: 8 cores, 62 GB RAM, 442 GB RAID1 (408 GB free), 47 ms from 130; not yet in Axonn's inventory on `main` (that change's task 7.1) |

What exists in code (`server/main` 7fcecedd18):

- `keep-a-sandboxs-workspace-on-its-gateway` (approved, in progress): a
  home per workspace (`Lagrange.Hosting.Beam.WorkspaceHome`, `sandbox/FR-1558`),
  the workspace verbs over the link (`FR-1559`), the move with a manifest
  (`Lagrange.Hosting.Beam.WorkspaceMove`, `FR-1561`), the gateway's own
  tenants image (an ext4 loop image through `storage/tasks/image.yml`),
  and the gateway's file snapshot (`FR-1562`). Its tasks 3.x, 4.x, 6.x and
  7.x are open. Its Non-Goals left Garage to "a separate plan"; its
  operator decision of 2026-12-03 chose to move Garage whole by layout.
- `storage/tasks/image.yml` already takes `mkfs` and `fstype: xfs` and grows
  XFS with `xfs_growfs`; `loop_host/tasks/loop_volume.yml` makes a sparse
  XFS image with `mkfs.xfs -q -f -m reflink=1`.
- The `objects` role runs one Garage per host on a LUKS volume
  (`encrypt-object-store-data-at-rest`, `deployment/FR-1577`), with the
  product's assets bucket and a backup key.
- Backups today on 130: restic `product-files-snapshot` over
  `/var/lib/<product>/tenants` with `--one-file-system` (all 32G, slots and
  `_build` included); pgBackRest for the platform and tenants clusters;
  `product-objects-sync` (rclone) of the product's buckets into the
  encrypted remote. The restic repository and that remote are in 130's
  Garage (`lagrange_backup_garage_local: true`).
- No person-facing git endpoint exists in Lagrange or in Axonn: every git
  call on a workspace goes through `Lagrange.Storage.Repository.git/3`.
- Published sites are served by Caddy on 130, proxied to the sandbox's
  service at its gateway's link address (`sandbox/FR-338`).

## Goals / Non-Goals

**Goals:** production holds no tenant workspace, slot or object once the
moves and their grace periods end; a slot seed costs metadata, not a full
copy; every step of a move is checked and resumable, and no step can lose
data or show one tenant another's.

**Non-Goals:** see proposal.md. Also: dedupe of copies the move writes
(a copy over the link is a full copy; slots share blocks again from their
next seed), XFS project quotas per tenant, and more than one home per
tenant.

## Decisions

### D1. Tenant data lives at its home; production keeps the platform's

Tenant data is a tenant's workspaces (with `.slots/*`, `.agent-home`,
`deps`, `_build`) and its objects: every object whose derived key is under
the tenant's prefix (`assets/FR-001`), and every bucket a tenant's
application owns. It lives on the tenant's home gateway: workspaces on
the gateway's XFS volume at today's path (`/var/lib/<product>/tenants`),
objects in that gateway's own Garage.

Production keeps the platform's own data: the Postgres clusters (the
tenants cluster included, see Non-Goals), the studio, the products'
objects outside any tenant prefix (Axonn's and Reelsberry's own), the
backup buckets, the restic repository and the escrow. Garage on 130 stays
the products' store; it is not a layout node of a gateway's Garage.

Decided (P1): studio uploads that a product stores under a tenant's prefix
in its own assets bucket are tenant data and move with the tenant. Decided
(P3): the tenants Postgres cluster stays on production.

This supersedes the operator decision of 2026-12-03 in
`keep-a-sandboxs-workspace-on-its-gateway` ("Garage moves whole by
layout"): the owner's words of 2026-12-06 keep the products' Garage on
production and give tenants a store at their home.

Rejected: one Garage cluster with 130 and the gateways as layout nodes.
Garage places partitions by zone and capacity, not by tenant, so a
tenant's objects would not be local to its sandboxes, and 130 would hold
tenant data. Rejected: tenant objects on the workspace volume as files.
The products already read objects through S3 (`Lagrange.Storage.Objects`),
and a tenant application gets S3 names (`deliver-tenant-apps-the-standard-variable-names`).

### D2. Placement: one record per tenant (`sandbox/FR-1581`)

`Lagrange.Hosting.Beam.TenantHome` (table `hosting_beam_tenant_homes`)
holds `tenant` (the storage tenant segment, the first segment of a
workspace key `<tenant>/workspaces/<environment>` and of an object key),
`gateway_id`, `state` (`:home`, `:moving`) and `moved_at`; identity
`one_home_per_tenant`. It is the one source of truth for where a tenant's
data lives. `Lagrange.Hosting.Beam.WorkspaceHomes.home/1` reads the
tenant segment of the key it is given and answers the tenant's home, so
`Lagrange.Storage.Backend` and every caller of `sandbox/FR-1558` keep their
interface. The same lookup gives `Lagrange.Storage.Objects` its endpoint.
`WorkspaceHome` is removed. A migration folds its rows into tenant rows and
refuses, naming the tenant, when one tenant's workspaces have two homes; the
operator moves them together with `workspace.move` first. No row means the
platform host's gateway, as before.

A gateway takes homes only when `Gateway.takes_homes` is true, set by the
operator (`mix lagrange.hosting.gateway.homes GATEWAY on|off`). A gateway
whose workspace volume fails the read-back of D3 never gets it set, because
its converge fails. With several eligible gateways, a tenant with no home is
homed on the eligible one whose link answered and whose workspace volume is
under 85% full, with the most free volume space, asked of the gateway's
service at that moment (one verb, `volume()`, answering size and free
bytes). Placement of a sandbox of a homed tenant goes only to its home; a
full home makes it wait (`sandbox/FR-343`), never spill. A tenant moves
between gateways only by the operator's move (D6). With no eligible gateway,
a new tenant is homed on the platform host's gateway, as today, so the
person's first preview still starts, and the move's report lists the tenant
as misplaced; the operator moves it when a gateway answers. Decided (P2):
a person is never kept waiting for a gateway to exist.

Rejected: keep a home per workspace and add one per tenant for objects.
Two records can disagree, and a workspace on one gateway would read its
objects over the link from another. Rejected: assign by hash of the tenant
over the gateways. Adding a gateway would re-home tenants without a move.

### D3. The gateway's workspace volume: XFS with reflink (`sandbox/FR-1579`)

The gateway role's tenants image (`storage/tasks/image.yml`, invoked in
`gateway/tasks/main.yml`) passes `mkfs: mkfs.xfs -q -f -m reflink=1 -L
<label>` and `fstype: xfs`, with `sparse: true` as `loop_volume.yml`
does, so a 300G image costs only what it holds. After the mount, a
read-back task runs `findmnt -no FSTYPE` and `xfs_info <root>` and fails
the converge unless the type is `xfs` and `reflink=1`. The role never
reformats: `image.yml` formats only an image it created in this run. An
existing ext4 image (one made by task 6.2 of
`keep-a-sandboxs-workspace-on-its-gateway`) fails the read-back; when it is
empty the operator removes it and converges again, otherwise its workspaces
are moved off first. On a block device instead of an image, the inventory
names the device and the same read-back holds.

The production host 130 gets no XFS: it has 1.7G free and cannot hold a
second copy of its 32G. Its tenant data leaves by the move (D6), and the
image empties.

Rejected: btrfs. It clones too, but the platform's other images, the
growth task and the operator's tooling are XFS or ext4. Rejected: an
XFS reformat of 130 in place (the earlier proposal), for the space reason
above.

### D4. Slot seeds clone (`sandbox/FR-1580`)

Every copy of a build tree into a slot or into the published build asks
for a clone and falls back to a plain copy:

| site | today | after |
|---|---|---|
| `Publish.Candidate.seed_script/3` (`_build`, `deps`) | `cp -a from to` | `cp -a --reflink=auto from to 2>/dev/null \|\| cp -a from to` |
| `MaterializedApp` published build (`_build/dev/.`) | `cp -a` | the same pair |
| `Publish.Phases` restore into a slot | `cp -an` | `cp -an --reflink=auto`, then `cp -an` on failure |

The fallback runs only when the clone form exits non-zero (a `cp` that does
not know the flag). The seed already exits 0 on any failure (a slower
compile, not a broken one), so the fallback is what keeps a seed from
silently doing nothing. Both copies stay inside one workspace, so on the
gateway's volume they share blocks. On 130's ext4 the flag is a no-op.

This group (D3, D4) ships alone, ahead of the rest, and needs nothing else
of this change.

### D5. The tenant store on the gateway (`sandbox/FR-1582`)

A gateway with `takes_homes` runs the `objects` role: one Garage on its own
LUKS volume (`deployment/FR-1577`), S3 on the link address and on the
address the gateway forwards to its sandboxes (the same forwarding the
pooler relay uses), its admin API on the link address only. The
platform's admin token for it lives in the platform host's escrow, mode
0600, as the launch key does.

Each tenant gets, at its claim on that gateway:

- a bucket `<product>-t-<tenant>`, holding the tenant's objects under the
  keys `assets/FR-001` derives today; the key is unchanged, only the bucket
  and endpoint differ;
- a key `<product>-t-<tenant>` allowed read and write on that bucket alone.

The platform reads and writes with a per-gateway platform key granted on
each tenant bucket. A sandbox gets only its tenant's key, delivered under
the S3 names of `deliver-tenant-apps-the-standard-variable-names`; the
platform fetches it from the home's admin API when it writes the
environment and stores it nowhere else, so the store itself is its one
source. `Lagrange.Storage.Objects` resolves `(bucket, key)` by the key's
tenant segment: a homed tenant on a remote gateway maps to that gateway's
endpoint and tenant bucket; anything else to today's store. The browser
never reaches a gateway store: assets are streamed by the platform
(`assets` spec) and the presign path stays on the platform host's store
for the products' own objects.

Rejected: one shared bucket per product on the gateway with tenant
prefixes. Garage grants keys per bucket, not per prefix, so a sandbox key
would reach every tenant. Rejected: a Garage per tenant. One process per
tenant for a few objects each.

### D6. The move of a tenant (`sandbox/FR-1583`)

`mix lagrange.hosting.tenant.move TENANT --to GATEWAY`, the batch form
`--from GATEWAY --to GATEWAY [--limit N]`, `--now`, `--status`, and
`--prune [--yes]`. It runs on the serving node through `mix host.eval`, as
`workspace.move` does. Each step is a `Lagrange.Hosting.Beam.TenantMove`
row update, so a stopped run resumes at the recorded step.

Steps 1 and 2 run at once. Steps 3 to 5, the only ones the tenant notices,
run in the nightly low-traffic window by default (P5): the command sets
`TenantMove.final_after` to the next start of the window
(`config :lagrange_hosting, :move_window`, default 02:00 to 05:00 UTC, set
from the products' traffic by task 7.1), and an Oban job,
`Lagrange.Hosting.Beam.TenantMoveWorker`, runs that tenant's final pass at
`final_after`. `--now` sets `final_after` to now. Within one window the
final passes of a batch run one tenant at a time per gateway pair, largest
first. A final pass that has not begun when the window ends waits for the
next night; one that has begun runs to its end, because stopping it
half-way would keep the tenant stopped longer.

1. **planned**: measure the tenant's files and bytes on the source
   (workspace service `tree`) and its objects (S3 list of its prefix and
   buckets). Refuse when the target volume's free space is under 1.2 times
   the bytes (the copy does not reflink) or the target store's free space
   under 1.2 times the objects' bytes. Create the tenant's bucket and key
   on the target (D5).
2. **copied**: warm copy while the tenant works. Workspaces through the
   workspace verbs of `WorkspaceMove` (per workspace, four at a time per
   gateway pair); objects with `rclone copy` from the source store into the
   tenant's bucket on the target. Nothing on the platform host is written.
3. **stopped**: `TenantHome.begin_move` (state `:moving`). New starts and
   publishes wait (`sandbox/FR-343`, the person sees starting). Wait for
   in-flight publishes and agent turns to end, up to 30 minutes, then give
   up this tenant with the step unchanged and go on to the next; stop the
   tenant's idle previews and published applications.
4. **verified**: final delta of every workspace and `rclone copy` again;
   then the manifests of `sandbox/FR-1561` per workspace (path, size, mode,
   sha256, git `fsck --connectivity-only` and `rev-parse HEAD`) and
   `rclone check --checksum` of every object, plus file and object counts on
   both sides. Any difference: `abort_move`, step `failed` with the first
   differing path or key; the old home stands and both copies remain.
5. **switched**: `TenantHome.finish_move` in the same transaction as the
   step; `grace_until = now + 3 days` (P4). Published applications that were
   running start at the new home. On the old host each workspace is renamed
   `<root>.moved-<date>` and made read-only (`chmod -R a-w`, owner root);
   the tenant's objects on the old store are no longer reached by any
   resolver, and the move removes the old store's grants for the tenant's
   key.
6. **pruned**: `--prune --yes` deletes an old copy only when
   `grace_until` has passed and a backup of the new home taken after
   `switched_at` is verified (P4): the newest snapshot of the new home
   tagged after `switched_at` lists every path of the move's verified
   manifest except the rebuildable trees of D7 (`restic ls`), and
   `rclone check --checksum` of the tenant's bucket against its backup
   remote reports no difference. A failed check names the first missing
   path or key, and the copy stays. The prune of
   `keep-a-sandboxs-workspace-on-its-gateway` (`workspace.prune`) refuses a
   `.moved-*` copy that a tenant move still keeps.

The order of a batch is largest tenant first, so 130's space returns as
early as possible. The tenant of 126 workspaces stops only for steps 3 to
5: the final delta plus the verify, not the first copy.

### D7. Backups (`sandbox/FR-1584`)

Today on 130: restic snapshots all of `/var/lib/<product>/tenants`
(workspaces, both slots, `_build`, `deps`), pgBackRest the platform and
tenants clusters, rclone the products' buckets.

Rebuildable trees leave the workspace backup, on every host (P6).
`product-files-snapshot` passes restic three excludes anchored at the
tenants root: `<root>/*/workspaces/*/_build`, `<root>/*/workspaces/*/deps`
and `<root>/*/workspaces/*/.slots/*/_build`. Sources, `.agent-home`,
`.git` and each slot's `_release` stay in the snapshot, so a restored
serving slot starts from its `_release` without a build, and a restored
workspace's next start fetches and compiles from its `mix.lock`, as a fresh
clone does. The anchors keep a person's own directory named `deps` or
`_build` deeper in a project in the backup.

After the moves:

| data | host | backup | into |
|---|---|---|---|
| a homed tenant's workspaces | gateway | `product-files-snapshot` of its tenants root without the rebuildable trees, tagged with the gateway (`sandbox/FR-1562`) | restic repository on 130's Garage, over the link |
| a homed tenant's objects | gateway | `product-objects-sync` of each `<product>-t-*` bucket, on 130's calendar | the encrypted remote on 130's Garage, `objects-<gateway>` |
| products' objects, backups, platform data | 130 | unchanged | unchanged |
| tenants cluster | 130 | pgBackRest, unchanged | unchanged |
| misplaced tenants on 130 | 130 | today's snapshot, which empties as tenants leave | unchanged |

No tenant data has its only backup on its own host. restic dedups by
content, so the first snapshot from the gateway costs the repository
little: the same chunks are already there from 130. The restore drill
restores one workspace of a homed tenant from the gateway's snapshot. The
offsite copy of the repository (operator decision 2026-12-03) stands.

### D8. What production still needs, and how it reaches the home

| need | path |
|---|---|
| published sites | Caddy on 130 proxies to the sandbox's service at its home's link address (`sandbox/FR-338`); unchanged |
| studio reads and writes | the workspace verbs (`sandbox/FR-1559`) |
| git | `Repository.git/3`, run at the home by the `git` verb; there is no person-facing git endpoint today, and one that lands later runs at the home the same way |
| agent turns, builds, releases | `run` at the home (`sandbox/FR-1560`) |
| objects | `Lagrange.Storage.Objects` to the home's store (D5) |
| backups | timers on the gateway into 130's repository (D7) |
| admin views | the platform database (`TenantHome`, `TenantMove`), files through the backend, object usage through the home's admin API; `tenant.move --status` is the operator's table |

### D9. Failure modes (`sandbox/FR-1585`)

- **The home is down.** The resolver answers `{:error, :home_unreachable}`
  for files and objects. The studio shows the workspace unavailable and
  keeps unsaved edits in the session; starts wait; Caddy's upstream fails
  and the platform's error handler answers the site with the unavailable
  page and 503 with `Retry-After`. The read-only old copy on 130 is never
  served: serving it would show old data and fork writes. A lost gateway is
  recovered by restoring its tenants from the repository to another
  gateway and recording the home there (the restore drill's path), an
  operator act.
- **The home's volume or store is full.** A write fails with a reason the
  person sees ("the workspace's disk is full"), the session keeps the
  edit, and nothing is written elsewhere. The disk alert watches the
  gateway's volume and store at 85%; placement stops giving the gateway new
  tenants at 85% (D2); a move refuses a target without 1.2 times the
  tenant's bytes (D6).
- **A tenant is mid-publish at the switch.** The move waits for the
  publish (step 3), and a publish asked during the move waits for the switch
  and runs at the new home. A publish is never interrupted.
- **The move stops halfway.** Every step is idempotent and recorded; the
  old home stands until step 5 commits, so a stopped move serves from the
  old home and resumes from its step.
- **Isolation.** A tenant's bucket key reaches its bucket only (D5), the
  workspace verbs keep their path check (`sandbox/FR-1559/S3`), and a move
  copies one tenant's tree into the same tenant's path.

### D10. Order of the work

1. D3 and D4: volume and seeds. Ships alone.
2. D2: tenant home, after `keep-a-sandboxs-workspace-on-its-gateway`'s
   placement by home (its task 4.4) lands.
3. D5: tenant store and the objects resolver.
4. D6: the move. D7: the gateway's object backups.
5. D9: the fail-closed paths not already covered.
6. Rollout, then Axonn's adoption.

### Reuse record

- `storage/tasks/image.yml`: makes, mounts, grows and reads back the
  volume; gains nothing but the XFS arguments and one read-back.
- `loop_host/tasks/loop_volume.yml`: the precedent for a sparse XFS image
  with `reflink=1`; its `mkfs` line is copied.
- `Lagrange.Hosting.Beam.WorkspaceHome` and `WorkspaceHomes`: re-keyed by
  tenant; the resolver's interface for `Lagrange.Storage.Backend` stays.
- `Lagrange.Hosting.Beam.WorkspaceMove`: the per-workspace copy and
  manifest, called by the tenant move.
- `Lagrange.Hosting.Beam.Placements` and the capacity queue
  (`sandbox/FR-343`): the wait while a home is full or moving.
- The `objects` role and its LUKS volume: the gateway's Garage.
- The `backups` role's `product-objects-sync` and `product-files-snapshot`:
  the gateway's backups.
- `rclone copy` and `rclone check --checksum` (already on hosts for the
  objects sync), `sha256sum`, `git fsck`.
- Considered and not used: Garage layout across hosts (D1), btrfs (D3),
  `duperemove` after the copy (a second step if the full copies matter),
  XFS project quotas (not asked for).

Enforcement: the read-back fails a converge without `reflink=1`
(`sandbox/FR-1579`); a test reads the seed script for the clone flag and its
fallback (`sandbox/FR-1580`); the identity `one_home_per_tenant` refuses a
second home; the move's switch is the only writer of a tenant's
`gateway_id` after its claim.

## Risks / Trade-offs

- [130 stays near full until the first prunes] → largest tenant first;
  the grace is 3 days and then waits only on the verified backup;
  hourly `fstrim` returns a deleted copy's blocks from the loop image to
  130's disk.
- [A copy over the link writes full files, so slots on the gateway cost
  full copies until their next seed] → 408 GB free on `axonn-gw2` against
  32G; slots share blocks from their next publish.
- [A gateway is one disk for its tenants between snapshots] → RAID1 on
  `axonn-gw2`, hourly snapshots off the host, the old copy for 3 days
  and until a backup of the new home is verified.
- [The gateway's admin token on 130 can create keys on every tenant
  bucket] → link address only, escrow mode 0600, as the launch key.
- [A tenant with a published application sees its site show the
  unavailable or starting page during steps 3 to 5] → only inside the
  nightly window unless the operator forces `--now`; seconds to minutes
  for a typical tenant; the stop is in the move's report.
- [A restore no longer holds `_build` and `deps`] → a restored workspace
  compiles on its next start, minutes instead of seconds; a serving slot
  keeps its `_release` and serves at once. A package withdrawn from Hex
  fails that compile; the person's published application still runs from
  `_release`.

## Migration Plan

1. Land D3 and D4; converge `axonn-gw2` with the XFS volume (Axonn task).
2. Land D2 and D5; converge `axonn-gw2` with its Garage; mark it
   `takes_homes`.
3. Move one internal tenant; run a studio session, an agent turn, a publish,
   an object read from the application, and a restore drill.
4. Move the rest with `--from axonn-prod --to axonn-gw2`, largest first,
   checking the report between batches.
5. Prune after 3 days once each new home's backup is verified; when 130
   homes no tenant, shrink its tenants image
   (`lagrange_tenants_size_gb`) to a small fallback.

Rollback: move a tenant back with the same command; until a prune, the old
copy is there.

## Forward review

### Related changes

- `keep-a-sandboxs-workspace-on-its-gateway` (approved): extended. This
  change re-keys its home by tenant, uses its verbs and move, and supersedes
  its Garage decision of 2026-12-03.
- `encrypt-object-store-data-at-rest` (approved): the gateway's Garage
  takes its LUKS volume.
- `deliver-tenant-apps-the-standard-variable-names`: delivers the tenant's
  key under S3 names; this change says which key.
- `own-a-remote-sandboxs-workspace-files`, `hand-running-sandboxes-to-a-new-gateway`:
  NFS-era gateway work, unaffected; NFS goes with the moves.

### Options

One-way door: where tenant data is stored, and the tenant home's schema.
Criteria, in order: no data lost, no isolation break, the person's
experience, 130's disk, operator effort.

| option | cost now | cost later | undo |
|---|---|---|---|
| A. home per tenant, store per gateway (chosen) | two resources, a resolver, role changes | per-gateway store to watch | move tenants back |
| B. extend the home per workspace, Garage by layout (2026-12-03) | Garage layout work only | tenant objects not local, 130 holds partitions | relayout |
| C. tenant objects as files on the volume | no Garage on the gateway | every S3 reader changes | rewrite readers |

### Load and time budget

A copy of 32G over the link at a measured rate is not known; at 50 MB/s it
is about 11 minutes of transfer, plus hashing on both sides. The largest
tenant's stop window is its final delta and verify; its verify hashes 11G
on each side, about 1 to 2 minutes at disk speed. Not measured.

### Complexity

O(files + objects) per tenant per move; O(tenants) per batch. Today 262
workspaces, about 12,500 files each.

### Resource bounds

Four workspace copies at once per gateway pair, one rclone per tenant, one
move per tenant (`TenantHome` state `:moving` is the lock). A crash leaves
a `TenantMove` row at its step and the old home recorded.

### Recursion and re-entry

A second command for a tenant already `:moving` resumes the open
`TenantMove`; it never starts a second one.

### Failure and degraded mode

D9.

### Security and tenancy

D5 and D9: a key per tenant bucket, the admin token only on the link, the
path check of the workspace verbs, the old copy read-only and never
resolved.

### Public interface

`Lagrange.Hosting.Beam.WorkspaceHome` is removed (BREAKING for a caller of
it; `WorkspaceHomes.home/1` keeps its signature). New: `TenantHome`,
`TenantMove`, `Gateway.takes_homes`, `mix lagrange.hosting.tenant.move`,
`mix lagrange.hosting.gateway.homes`, the `volume()` verb.

### Observability

`tenant.move --status`: per tenant its step, `final_after`, bytes, files,
objects, grace and the prune's backup check. Telemetry on each step and each failure. The disk alert on each
home's volume and store. The misplaced count in the report.

### Second and third step

A second sandbox gateway is marked `takes_homes`; new tenants spread by
free space. At 10x tenants a gateway fills, and the operator moves tenants
to a new one with the same command. Dedupe of moved slots and per-tenant
XFS project quotas are the next steps if space or fairness bites.

## Product decisions

Decided 2026-12-06 by the coordinator, on the owner's words, the product
rule (tolerate and repair, never block a person) and common practice.
None is open.

| | decision | source | where |
|---|---|---|---|
| P1 | Studio uploads under a tenant's prefix are tenant data and move. | the owner: "all tenant data" | D1, `sandbox/FR-1582` |
| P2 | With no eligible gateway, a new tenant starts on production, listed as misplaced, and moves later. | the product rule: a person is never blocked | D2, `sandbox/FR-1581/S3` |
| P3 | The tenants Postgres cluster stays on production. | the owner scoped the move to tenant files and garage; the platform keeps its databases | D1, Non-Goals |
| P4 | The old copy is pruned after 3 days, and only once a backup taken at the new home after the switch is verified. | 130 has 1.7G free, so 7 days is too long; the verified backup is the real guard | D6, `sandbox/FR-1583/S4` |
| P5 | A move's final copy and switch run per tenant in a nightly low-traffic window by default; the operator can force it now. | the product rule: the unavailable page shows only inside that window | D6, `sandbox/FR-1583/S6` |
| P6 | Backups leave out what can be rebuilt (`_build`, `deps`, each slot's `_build`) and keep `_release` and the sources; a restore rebuilds from the lock. | common practice: back up sources and artifacts that cannot be rebuilt | D7, `sandbox/FR-1584/S2` |

## Open Questions

Measurements the change does not need before approval, taken by the
operator before the rollout:

- The products' low-traffic hours, from Caddy's access logs, to set
  `:move_window`.

- Which of the 36G in 130's Garage are tenant objects, products' objects
  and the backup repository (`garage bucket list`, `garage bucket info`).
- The link's sustained throughput from 130 to `axonn-gw2`.
- Whether any `WorkspaceHome` row exists in production yet.
