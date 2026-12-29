## ADDED Requirements

### Requirement: `deployment/FR-9354` - a loop host whose loop root cannot clone gets the loop volume

`lagrange_loop_volume` SHALL default to `auto`: the converge probes the loop root (or its nearest existing parent) with
`cp --reflink=always` of a scratch file, and when the probe fails it SHALL make and fill the sparse XFS loop volume
(`mkfs.xfs -m reflink=1`, the existing `loop_volume.yml` rules: sized from the free space, moved piece by piece while
idle, fstab bind mounts). `true` keeps it on and `false` off. A loop root already on a reflink file system SHALL be
left as it is. The probe SHALL run in check mode and leave no file.

#### Scenario: the probe tells full copies from clones {#deployment/FR-9354/S1}
- **GIVEN** a loop root, or a missing one under an existing parent, where `cp --reflink=always` fails
- **WHEN** `lagrange-loop-volume probe` runs
- **THEN** it prints `full FSTYPE`; where the clone succeeds it prints `reflink`; no probe file is left

#### Scenario: auto turns the volume on by the probe {#deployment/FR-9354/S2}
- **GIVEN** the role's defaults
- **WHEN** the loop host converges
- **THEN** `lagrange_loop_volume` is `auto`, the volume tasks run unless it is `false`, and the package, image and move tasks run only after the probe and only when it is on or the probe found full copies
