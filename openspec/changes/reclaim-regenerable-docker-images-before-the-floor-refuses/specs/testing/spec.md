## ADDED Requirements

### Requirement: `testing/FR-1531` - below the floor the seat removes per-tree images it can regenerate before it refuses

When the Docker VM's free disk is below the floor of `testing/FR-945`, and
after the reclaim of `testing/FR-1377` has run and the disk was read again,
the heavy run SHALL list the seat's images and remove each image that meets
every one of these: its tag is a full git object id (40 hex digits, or 64 for
a SHA-256 repository); no container in any state uses it; it was created
more than `min_age_h` hours ago (default 24); it is not among the newest
`keep` (default 2) images of its image repository; and its tag is neither
the HEAD commit nor the HEAD tree of any worktree of the running run's
repository or of any checkout named in `roots`. It SHALL remove them oldest
first with `docker image rm TAG` and never with `--force`, read the free disk
again after each removal, and stop when the free disk reaches twice the floor,
after `max` removals (default 6), or when no image qualifies. It SHALL NOT
remove a volume, an untagged image, or an image whose tag is not a git id,
and an image repository other than the running repository's SHALL be treated
the same as its own. The setting is `docker_reclaim_images:` in the section
that holds `docker_free_floor`, a keyword of `keep`, `min_age_h`, `max` and
`roots`; `false` SHALL skip this tier, and `docker_reclaim: false`
(`testing/FR-1377`) SHALL skip it too. With Docker unreachable the run SHALL
behave as `testing/FR-945/S3` says and remove nothing.

#### Scenario: the oldest idle tree of another repository is removed and the run goes on {#testing/FR-1531/S1}
- **GIVEN** a Docker VM with 2.4 GB free, the default floor, and three images `other-sandbox:T1` (1.95 GB, 4 days old), `T2` (1 day old) and `T3` (2 hours old), each a 40-hex tag with no container
- **WHEN** a `prepush` heavy run starts
- **THEN** it runs `docker image rm other-sandbox:T1` without `--force`, reads 4.35 GB free, keeps `T2` and `T3` (the newest two), prints one reclaim line naming `T1`, and runs its steps

#### Scenario: an image a running container uses is kept {#testing/FR-1531/S2}
- **GIVEN** the images of S1 with a running container on `other-sandbox:T1`
- **WHEN** a `prepush` heavy run starts
- **THEN** no `image rm` names `T1`, and the run refuses as `testing/FR-945/S1` does

#### Scenario: the HEAD tree of a named checkout is kept {#testing/FR-1531/S3}
- **GIVEN** the images of S1 with `keep: 0`, `roots: ["/seat/other"]`, and `T1` the tree of the HEAD of a worktree of `/seat/other`
- **WHEN** a `prepush` heavy run starts
- **THEN** `T1` is not removed and `T2`, a day old, is removed first

#### Scenario: a young image is kept {#testing/FR-1531/S4}
- **GIVEN** `keep: 0`, an image of 3 hours and one of 4 days, `min_age_h` at its default, and 2.4 GB free
- **WHEN** a `prepush` heavy run starts
- **THEN** only the image of 4 days is removed

#### Scenario: only per-tree tags are touched, and never by force {#testing/FR-1531/S5}
- **GIVEN** an image `alpine:3.20.10`, an image `postgres:16`, an untagged image, a volume, and the images of S1, with 2.4 GB free
- **WHEN** a `prepush` heavy run starts
- **THEN** the commands run are `docker image rm other-sandbox:T1` and no `docker volume`, no `--force`, and no command naming the other three

#### Scenario: the bound stops the pass {#testing/FR-1531/S6}
- **GIVEN** `keep: 0`, `max: 1`, three qualifying images whose removal frees 0.3 GB each, and 2.4 GB free
- **WHEN** a `prepush` heavy run starts
- **THEN** one image is removed, 2.7 GB is read, and the run refuses as `testing/FR-945/S1` does

#### Scenario: the switches skip the tier {#testing/FR-1531/S7}
- **GIVEN** the images of S1 and, in turn, `docker_reclaim_images: false` and `docker_reclaim: false`
- **WHEN** a `prepush` heavy run starts
- **THEN** no `image rm` runs and the run refuses as `testing/FR-945/S1` does

### Requirement: `testing/FR-1503` - the pass records what it freed and the refusal names the largest holders

For each image the pass of `testing/FR-1531` removes, it SHALL append a row to
`gatehouse/docker-reclaim.tsv` in the state directory that holds the seat
history (`Gatehouse.HeavyRun.Seat.history_path/0`): the time, `image`, the
tag, the size `docker image ls` listed, the free disk before and after the
removal, and the run's root. The run SHALL print one line `heavy run:
reclaimed N images (listed S): TAGS; Docker VM free A before, B after`. When
the free disk is still below the floor after the pass, the refusal SHALL keep
the text of `testing/FR-945/S1` and add, one per line, the five largest images
with their size, their age in days, and why each was kept (in use by a named
container, newest of its repository, HEAD of a named checkout, younger than
`min_age_h`, not a git id, or beyond `max`). A run that removes nothing SHALL
write no row.

#### Scenario: the row and the line {#testing/FR-1503/S1}
- **GIVEN** the images and the run of `testing/FR-1531/S1`
- **WHEN** the pass has removed `T1`
- **THEN** `docker-reclaim.tsv` holds one row naming `other-sandbox:T1`, a listed size of 1.95 GB, 2.4 GB before and 4.35 GB after, and the run printed one line naming `T1`, `2.4 GB` and `4.35 GB`

#### Scenario: the refusal names the holders {#testing/FR-1503/S2}
- **GIVEN** 807 MB free, six images all kept (two newest of their repository, three in use, one younger than the age), and `docker_reclaim_images` at its defaults
- **WHEN** a `prepush` heavy run starts
- **THEN** it refuses with `807 MB free, below the 3 GB floor` and `docker system df`, then five lines naming the five largest images with size, age and reason, and no row is written

#### Scenario: no Docker, no record {#testing/FR-1503/S3}
- **GIVEN** Docker is not running
- **WHEN** a `prepush` heavy run starts
- **THEN** it prints that the disk check was skipped, as `testing/FR-945/S3` says, and writes no row
