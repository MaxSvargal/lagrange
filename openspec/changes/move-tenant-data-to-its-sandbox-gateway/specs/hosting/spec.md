## ADDED Requirements

### Requirement: `sandbox/FR-1579` — a gateway's workspace volume clones copies

A remote gateway that holds workspaces SHALL hold them on an XFS
filesystem made with `reflink=1`. The converge SHALL read back the mounted
filesystem's type and its reflink flag, and SHALL fail, naming the volume,
its type and the flag it found, when either differs; it SHALL never
reformat a volume that already exists.

#### Scenario: a new volume is XFS with reflink {#sandbox/FR-1579/S1}
- **GIVEN** a gateway host with no workspace volume
- **WHEN** the gateway role converges it
- **THEN** the workspace root is mounted from an XFS filesystem whose `xfs_info` reports `reflink=1`, and a second converge reports no change

#### Scenario: an existing volume of another kind is refused, not reformatted {#sandbox/FR-1579/S2}
- **GIVEN** a gateway whose workspace root is mounted from an ext4 image holding one file
- **WHEN** the gateway role converges it
- **THEN** the converge fails at the read-back naming the root, `ext4` and the missing reflink, and the file is still there

### Requirement: `sandbox/FR-1580` — a slot seed clones where the volume can

Every copy of a `_build` or `deps` tree into a release slot or into the
published build SHALL ask for a copy-on-write clone (`cp -a
--reflink=auto`), and SHALL fall back to a plain `cp -a` when the copy
program refuses the flag. A seed SHALL keep the modes and times Mix
compares, wherever it runs.

#### Scenario: a seed on a reflink volume shares the blocks {#sandbox/FR-1580/S1}
- **GIVEN** a serving slot with a 200 MB `_build` on an XFS volume made with `reflink=1`
- **WHEN** a `:reload` candidate is seeded from it
- **THEN** the candidate's `_build` has the same files, modes and times, and the volume's used space grew by less than 10 MB

#### Scenario: a copy program without the flag still seeds {#sandbox/FR-1580/S2}
- **GIVEN** a `cp` on the path that exits non-zero on `--reflink=auto`
- **WHEN** a `:reload` candidate is seeded
- **THEN** the candidate's `_build` and `deps` hold the serving slot's files with their modes and times

### Requirement: `sandbox/FR-1581` — a tenant has one home, and all its data lives there

Each tenant SHALL have at most one home gateway, recorded once on the
platform, and every workspace, release slot and object of that tenant
SHALL live at that home. A workspace's home SHALL be its tenant's home.
A tenant with no home that needs one SHALL be homed on the gateway that
takes homes, whose link has answered and whose workspace volume is under
85% full, with the most free volume space; when no such gateway exists it
SHALL be homed on the platform host's gateway and listed by the move's
report as misplaced. A sandbox of a homed tenant SHALL be placed only on
its tenant's home, and SHALL wait as `sandbox/FR-343` orders when the
home has no room.

#### Scenario: the tenant's workspaces follow one record {#sandbox/FR-1581/S1}
- **GIVEN** a tenant homed on `acme-gw2` with two workspaces
- **WHEN** the platform resolves each workspace and the tenant's object store
- **THEN** all three resolve to `acme-gw2`, read from one tenant home row

#### Scenario: a new tenant goes to the eligible gateway with the most room {#sandbox/FR-1581/S2}
- **GIVEN** `gw-a` taking homes with 100 GB free, `gw-b` taking homes with 300 GB free but 90% full, `gw-c` not taking homes with 400 GB free, all links answered
- **WHEN** a tenant with no home starts its first sandbox
- **THEN** the tenant is homed on `gw-a` and its sandbox is placed there

#### Scenario: no eligible gateway homes the tenant on the platform host, listed {#sandbox/FR-1581/S3}
- **GIVEN** no gateway takes homes whose link has answered
- **WHEN** a tenant with no home starts its first sandbox
- **THEN** it starts on the platform host's gateway, and the move's report lists the tenant as misplaced

#### Scenario: a full home makes the start wait, never spill {#sandbox/FR-1581/S4}
- **GIVEN** a tenant homed on `gw-a`, with no room on `gw-a` and room on `gw-b`
- **WHEN** the tenant's sandbox starts
- **THEN** it waits in the capacity queue for `gw-a`, its owner sees it starting, and nothing is placed on `gw-b`

### Requirement: `sandbox/FR-1582` — a tenant's objects live in its home's object store

A gateway that takes homes SHALL run its own object store for the tenants
it homes. A tenant's objects SHALL be read and written at its home's store, in a
bucket of that tenant's own under the same key the platform derives today,
by the platform and by the tenant's sandboxes. Each tenant SHALL have its
own access key there that reaches only that tenant's bucket, and a sandbox
SHALL be given only its own tenant's key. Objects outside any tenant's
prefix, and the backup buckets, SHALL stay in the platform host's store.

#### Scenario: the platform reads a homed tenant's object at its home {#sandbox/FR-1582/S1}
- **GIVEN** tenant `t1` homed on `acme-gw2` and an object at key `t1/assets/a.png` moved there
- **WHEN** the platform reads that key
- **THEN** the bytes come from `t1`'s bucket in `acme-gw2`'s store, and the platform host's store is not asked

#### Scenario: one tenant's key cannot read another tenant's bucket {#sandbox/FR-1582/S2}
- **GIVEN** tenants `t1` and `t2` homed on the same gateway, each with its own bucket
- **WHEN** a request signed with `t1`'s key lists or reads `t2`'s bucket
- **THEN** the store refuses it with access denied and returns no key or byte of `t2`

#### Scenario: a product's own objects stay on the platform host {#sandbox/FR-1582/S3}
- **GIVEN** an object at `site/logo.png`, outside any tenant's prefix, and the backup bucket
- **WHEN** every tenant has moved to `acme-gw2`
- **THEN** both are read from the platform host's store and neither exists in `acme-gw2`'s store

### Requirement: `sandbox/FR-1583` — a tenant moves whole, verified, and its old copy goes only after a grace period

An operator command SHALL move one tenant, or every tenant of a gateway,
to another home, recording each step per tenant so that a run stopped at
any step resumes from that step. The move SHALL copy the tenant's
workspaces and objects while the tenant works. Its final pass SHALL run in
the move's nightly low-traffic window, unless the operator forces it to
run at once, and until then the tenant SHALL keep working. The final pass
SHALL stop the tenant's sandboxes, copy what changed, and switch the tenant's home only when the
manifests of both copies (path, size, mode and content hash of every file;
key, size and checksum of every object) and their counts are equal. A
move that fails any check SHALL keep the old home and both copies. After
the switch the old copy SHALL be made read-only and kept for a grace
period of 3 days by default; it SHALL be deleted only by the operator's
prune, and only after the grace period has passed and a backup of the new
home taken after the switch has been verified to hold every file of the
move's manifest, except the trees `sandbox/FR-1584` leaves out, and every
object of the tenant. A tenant with a publish in flight SHALL
NOT be switched until that publish ends; a publish asked for during the
switch SHALL wait and run at the new home.

#### Scenario: verified, then switched, then kept read-only {#sandbox/FR-1583/S1}
- **GIVEN** tenant `t1` homed on the platform host with two workspaces and three objects
- **WHEN** the operator moves `t1` to `acme-gw2`
- **THEN** the manifests and counts are equal before the home changes, `t1` resolves to `acme-gw2` afterwards, and the old copy is still on the platform host with no write bit set

#### Scenario: a differing checksum keeps the old home {#sandbox/FR-1583/S2}
- **GIVEN** a move of `t1` whose copy of one object differs in checksum
- **WHEN** the verify step runs
- **THEN** the move fails naming the object, `t1` stays homed on the platform host, and both copies remain

#### Scenario: a stopped run resumes at its step {#sandbox/FR-1583/S3}
- **GIVEN** a move of `t1` stopped after its first copy was recorded
- **WHEN** the operator runs the same command again
- **THEN** the move goes on from the final pass, and no file is copied twice in full

#### Scenario: the prune refuses before the grace period or without a verified new backup {#sandbox/FR-1583/S4}
- **GIVEN** `t1` switched 2 days ago, `t2` switched 4 days ago whose only snapshot of the new home since lacks one source file of the manifest, and `t3` switched 4 days ago with a snapshot holding every manifest file and a bucket backup equal to its bucket
- **WHEN** the operator prunes
- **THEN** `t3`'s old copy is deleted, `t1`'s and `t2`'s are not, and the report names `t1`'s time left and `t2`'s missing file

#### Scenario: a publish in flight holds the switch, and a new one waits {#sandbox/FR-1583/S5}
- **GIVEN** a move of `t1` reaching its final pass while `t1` has a publish running
- **WHEN** the publish is still running and `t1`'s owner asks for another publish
- **THEN** the switch waits for the running publish to end, the new publish waits for the switch, and it runs at the new home

#### Scenario: the final pass waits for the nightly window unless forced {#sandbox/FR-1583/S6}
- **GIVEN** a move window of 02:00 to 05:00, and tenants `t1` and `t2` whose first copy is recorded at 14:00
- **WHEN** the operator moves `t1` without forcing and `t2` with `--now`
- **THEN** `t1`'s sandboxes keep running and its final pass starts at 02:00 the next night, and `t2`'s final pass starts at once

### Requirement: `sandbox/FR-1584` — tenant data at a home is backed up off that home

A gateway that is any tenant's home SHALL back up its workspaces and its
object store's tenant buckets into the product's backup repository on the
platform host, on the platform host's schedule, tagged with its host name.
No tenant data SHALL have its only backup on the host that holds it. A
workspace backup on any host SHALL leave out what can be rebuilt from the
workspace's lock (its `_build`, its `deps` and each release slot's
`_build`) and SHALL hold every other file, each slot's `_release`
included.

#### Scenario: the home's objects reach the platform's repository {#sandbox/FR-1584/S1}
- **GIVEN** the backup units rendered for a gateway `acme-gw2` that homes tenants
- **WHEN** the units are read
- **THEN** a timer syncs each tenant bucket of `acme-gw2`'s store into the encrypted backup remote on the platform host, on the platform host's calendar, tagged `acme-gw2`

#### Scenario: a workspace snapshot leaves out only rebuildable trees {#sandbox/FR-1584/S2}
- **GIVEN** a workspace holding `lib/app.ex`, `lib/deps/notes.md`, `deps/`, `_build/`, `.slots/a/_build/` and `.slots/a/_release/`
- **WHEN** the files snapshot runs over the tenants root
- **THEN** the snapshot holds `lib/app.ex`, `lib/deps/notes.md` and `.slots/a/_release/`, and none of `deps/`, `_build/` or `.slots/a/_build/`

### Requirement: `sandbox/FR-1585` — a tenant whose home is down or full fails closed

When a tenant's home does not answer, the platform SHALL NOT read or serve
any old copy of the tenant's data and SHALL NOT write the tenant's data to
another host. The studio SHALL show the workspace as unavailable and keep
unsaved edits, a start SHALL wait, and a visitor of the tenant's published
site SHALL get the platform's unavailable page with status 503. A write
refused because the home's volume or store is full SHALL fail that write
with a reason the person sees, and SHALL change nothing else.

#### Scenario: a down home serves no stale copy {#sandbox/FR-1585/S1}
- **GIVEN** `t1` moved to `acme-gw2` with its old copy still on the platform host, and `acme-gw2`'s link down
- **WHEN** the studio reads a file of `t1` and a visitor opens `t1`'s published site
- **THEN** the read answers unavailable, the visitor gets 503 with the unavailable page, and no file of the old copy is opened

#### Scenario: a full home refuses the write and keeps the rest {#sandbox/FR-1585/S2}
- **GIVEN** `t1`'s home whose workspace volume has no space left
- **WHEN** the studio saves a file of `t1`
- **THEN** the save fails with "the workspace's disk is full", the session keeps the edit, and no other host receives the file
