## MODIFIED Requirements

### Requirement: `verification/FR-1186` - a lane is cut from the base's upstream

`mix gatehouse.lane.new NAME` without `--base` SHALL cut the lane from the
mirror ref of the configured base branch as `testing/FR-1234` resolves it
(the estate's `MIRROR_REMOTE/BRANCH` when the estate declares the
repository and the checkout has that remote, else `BASE@{upstream}`) when
there is one, and from the local base branch only when there is none. The
local base branch SHALL NOT be the default start of a lane while a mirror
ref exists. The command SHALL print the ref it cut from and its source.

#### Scenario: a local main behind its upstream {#verification/FR-1186/S1}
- **GIVEN** a local `main` 53 commits behind `origin/main`
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane's branch starts at `origin/main`

#### Scenario: a base with no upstream {#verification/FR-1186/S2}
- **GIVEN** a repository whose base branch has no upstream
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane starts at the local base branch

#### Scenario: the estate's mirror, not the upstream {#verification/FR-1186/S3}
- **GIVEN** an estate declaring the repository with mirror remote `server`, and a checkout whose `main` tracks `origin/main` while `server/main` is 12 commits ahead of it
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane's branch starts at `server/main` and the output names `server/main` and `estate`
