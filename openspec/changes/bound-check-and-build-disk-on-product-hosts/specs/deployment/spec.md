## ADDED Requirements

### Requirement: `deployment/FR-2230` - a converge does not promise more image space than the disk can back

The storage role SHALL, before it makes or grows a loop image, refuse the converge when the sum, over the images, of each image's ceiling less its present size exceeds the free space of the filesystem that holds them less `lagrange_image_floor_gb` (default 10). The refusal SHALL name the added ceiling, the free space and the floor, and SHALL change nothing. An image whose ceiling is not above its present size SHALL add nothing.

#### Scenario: the ceilings it adds exceed the free space {#deployment/FR-2230/S1}
- **GIVEN** images of 20, 20 and 20 GB, none of which exists, and 40 GB free with a floor of 10
- **WHEN** the check runs
- **THEN** it fails naming 60, 40 and 10, and no image exists afterwards

#### Scenario: images that already exist add nothing {#deployment/FR-2230/S2}
- **GIVEN** the same images, all of which exist at their ceilings, and 13 GB free
- **WHEN** the check runs
- **THEN** it passes

### Requirement: `deployment/FR-2231` - what a CI build writes lives on a volume of fixed size

The `ci` role SHALL mount a loop image of `lagrange_ci_volume_gb` (default 10) gigabytes at each path of `lagrange_ci_volumes`, by default the build checkout (`lagrange_build_dir`) and the build account's runner `builds` directory, owned by the build account, and SHALL run the ceiling check of `deployment/FR-2230` over them first. A directory that holds files and is not yet a mount point SHALL have its entries moved onto the volume, none left hidden under the mount.

#### Scenario: the volumes {#deployment/FR-2231/S1}
- **WHEN** the role's defaults are rendered
- **THEN** `lagrange_ci_volumes` holds the build checkout and the build account's `builds` directory, each of the ceiling's size, owned by the build account

#### Scenario: existing files move onto the volume {#deployment/FR-2231/S2}
- **GIVEN** a directory that is not a mount point and holds two entries
- **WHEN** it is parked, mounted and filled
- **THEN** both entries are in the directory and the parking directory is gone, and a second run changes nothing

#### Scenario: a full volume stops the move {#deployment/FR-2231/S3}
- **GIVEN** a parked directory whose second entry cannot be moved
- **WHEN** it is filled
- **THEN** the run fails naming that entry, the first entry is on the volume and the second stays parked

### Requirement: `deployment/FR-2232` - each converge prunes releases and the build checkout

The `ci` role SHALL run `release.sh prune` over the product's root on every converge, and `git gc --prune=now` in the build checkout when it is a git repository, so staged and deployed releases beyond `current`, `previous`, `previous-2` and the slots' releases do not accumulate.

#### Scenario: the converge prunes {#deployment/FR-2232/S1}
- **WHEN** the prune task runs
- **THEN** `release.sh prune` runs with the product's root and release name, and `git gc --prune=now` runs in the build checkout; with no `.git` in the checkout the gc is skipped
