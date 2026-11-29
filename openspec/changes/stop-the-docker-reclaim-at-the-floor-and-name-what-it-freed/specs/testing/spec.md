## ADDED Requirements

### Requirement: `testing/FR-1517` - the Docker reclaim prunes the cache first, stops at the floor and names what it freed

When the Docker VM's free disk is below the floor of `testing/FR-945` and the
reclaim of `testing/FR-1377` runs, the heavy run SHALL first run
`docker builder prune -f` and then `docker image prune -f` (dangling images
only), read each command's reported reclaimed space, and read the free disk
again. It SHALL run `docker container prune -f` only when the free disk is
still below the floor after those two, and read the free disk again after it.
It SHALL NOT run `docker volume prune`, `docker system prune`, any prune with
`-a` or `--all`, or any command that names a container or an image, so a
volume, a tagged image and an image a container uses are never removed. When
the last reading is at or above the floor, the run SHALL print one line
`heavy run: reclaimed T (build cache C, dangling images D[, stopped containers
S]); Docker VM free A before, B after` and run its steps. When it is still
below, the refusal SHALL keep the text of `testing/FR-945/S1` with the last
reading and add `after reclaiming T (build cache C, dangling images D,
stopped containers S)`. A command that fails or reports no readable size
SHALL be named in the line or the refusal as `unknown` and SHALL NOT stop the
pass; the readings of the free disk decide.

#### Scenario: the build cache alone lifts the disk and the stopped containers stay {#testing/FR-1517/S1}
- **GIVEN** a probe reading 46 MB free, then 7.2 GB, the default 3 GB floor, `docker builder prune -f` reporting `Total: 8.4GB` and `docker image prune -f` reporting `Total reclaimed space: 0B`
- **WHEN** a `prepush` heavy run starts
- **THEN** the commands run are `docker builder prune -f` and `docker image prune -f` in that order, no `docker container prune` runs, the run prints `heavy run: reclaimed 8.4 GB (build cache 8.4 GB, dangling images 0 B); Docker VM free 46 MB before, 7.2 GB after`, and it runs its steps

#### Scenario: still below after every tier, the refusal names what was freed {#testing/FR-1517/S2}
- **GIVEN** a probe reading 807 MB, then 1.0 GB, then 1.1 GB, the build cache reporting 210 MB, dangling images 0 B and stopped containers 95 MB
- **WHEN** a `prepush` heavy run starts
- **THEN** `docker container prune -f` runs after the other two, the run refuses with `the Docker VM has 1.1 GB free, below the 3 GB floor`, `docker system df` and `after reclaiming 305 MB (build cache 210 MB, dangling images 0 B, stopped containers 95 MB)`, and runs no step

#### Scenario: nothing in use is touched {#testing/FR-1517/S3}
- **GIVEN** a probe reading 807 MB before and after every command, a running container on an untagged image, a stopped container, a tagged image and a volume
- **WHEN** a `prepush` heavy run starts
- **THEN** every command run is one of `docker builder prune -f`, `docker image prune -f`, `docker container prune -f` and the `df` probe, none names a container, an image or a volume, and none carries `-a`, `--all` or `--volumes`

#### Scenario: a failing prune does not stop the pass {#testing/FR-1517/S4}
- **GIVEN** a probe reading 46 MB, then 3.4 GB, `docker builder prune -f` exiting 1 with `Error response from daemon`, and `docker image prune -f` reporting `Total reclaimed space: 3.3GB`
- **WHEN** a `prepush` heavy run starts
- **THEN** the run prints `heavy run: reclaimed 3.3 GB (build cache unknown, dangling images 3.3 GB); Docker VM free 46 MB before, 3.4 GB after`, runs no `docker container prune`, and runs its steps
