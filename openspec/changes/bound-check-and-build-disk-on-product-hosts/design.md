# Design

## Evidence

- Owner, 2026-12-08: "Check runs on the prod server must not fill the disk beyond a quota."
- Prod: 119 GB disk, 13 GB free. `/var/lib/axonn` holds sparse images of 40, 20 and 20 GB; the CI builds run in `axonn-build.slice` (`platform/templates/product-build.slice.j2`), which bounds CPU, memory and IO weight and no disk.
- `release.sh prune` exists and is tested (`release_rollback_depth_test.exs`), keeps `current`, `previous`, `previous-2` and every slot's release, and nothing in a converge calls it.

## Decisions

- **D1 The refusal counts what a converge adds.** The images on prod already promise more than the disk has, so a rule that compares every ceiling with the free space would refuse every converge there and park the owner's other work. The role sums, per image, the ceiling less its present apparent size (the whole ceiling for a missing image) and refuses when the sum exceeds free space less the floor. A converge that adds nothing passes; one that creates or grows an image beyond what the disk can back is refused before any image is touched.
- **D2 A volume is the bound.** A loop image is the one way the roles bound a directory with the filesystem itself (`storage/tasks/image.yml`, the loop volume, the backup target). A directory quota would need `prjquota` on the root filesystem. The build checkout and the build account's `builds` directory are two images, 10 GB each, mounted at those paths.
- **D3 Existing files move, never hide.** Mounting over a directory hides its files and keeps their blocks on the root filesystem. `lagrange-ci-volume park DIR` renames a directory that is not a mount point to `DIR.parked`; after the mount `lagrange-ci-volume fill DIR` moves each entry onto the volume and removes the parking directory. A move that fails because the volume is full stops, names the entry and leaves the rest parked.
- **D4 Prune is the release script's.** The converge runs `release.sh prune` with the product's root, so the rule for what stays is the one the deploy already tests, and `git gc --prune=now` in the build checkout as the build account.

## Risks / Trade-offs

- The first converge moves the build checkout; a deploy running at that time sees the directory vanish. The host task says to converge with no deploy running.
- A volume smaller than the checkout's pack files fails the move; the checkout stays parked and the next deploy re-clones into the empty volume.

## Forward review

### Related changes

`back-up-tenant-databases-off-the-platform-host` is the sibling hotfix; it adds a role and edits other roles. Another lane edits `gateway` and `tenants.img`; this change touches neither.

### Options

Two-way door: `lagrange_image_floor_gb: 0` and `lagrange_ci_volumes: []` restore today's behaviour. A directory quota instead of an image was rejected (D2); pruning in a timer was rejected because the owner asked for a prune on each converge.

### Load and time budget

One `df`, one `stat` per image and one `release.sh prune` per converge; the first converge's move copies at most the volume's size.

### Complexity

O(images) and O(releases).

### Resource bounds

The two volumes hold at most 20 GB between them, and their ceilings are counted by D1.

### Recursion and re-entry

All tasks are idempotent: a second converge parks nothing (the directory is a mount point), moves nothing and prunes nothing new.

### Failure and degraded mode

A refused converge changes nothing and names both figures. A failed move leaves the files in the parking directory.

### Security and tenancy

The volumes are owned by the build account with the modes the directories had; no new account or grant.

### Public interface

New inventory values: `lagrange_image_floor_gb`, `lagrange_ci_volumes`, `lagrange_ci_volume_gb`.

### Observability

The refusal message and `release.sh`'s `pruning ...` lines in the converge output.

### Second and third step

A product that serves more images adds them to `lagrange_images` and the refusal covers them.
