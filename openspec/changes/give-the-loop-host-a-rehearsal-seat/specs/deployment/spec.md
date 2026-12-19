## ADDED Requirements

### Requirement: `deployment/FR-9356` - the rehearsal seat's account lives on its own quota-bound filesystem

With `lagrange_loop_rehearsal: present`, the `loop_host` role SHALL make a sparse XFS image of `lagrange_loop_rehearsal_size_gb` gigabytes at `lagrange_loop_rehearsal_image`, an fstab line mounting it at `lagrange_loop_rehearsal_mount` with `loop,nodev,nosuid,prjquota`, the mount, the account `lagrange_loop_rehearsal_user` with its home at `MOUNT/home`, project `lagrange_loop_rehearsal_project_id` on that home with a hard block limit of `lagrange_loop_rehearsal_quota_gb` gigabytes, the account's `~/.config/systemd/user` and `~/loops`, and lingering for the account. Each step SHALL act only when the host differs from it, so a converge right after a converge changes nothing. In check mode the role SHALL name each change and make none.

#### Scenario: the account's home is on its own image with a project quota {#deployment/FR-9356/S1}
- **GIVEN** a host with no rehearsal seat
- **WHEN** the role converges with `lagrange_loop_rehearsal: present`
- **THEN** the image is formatted XFS, the fstab line carries `prjquota`, the mount is up, the account's home is under the mount, the home carries the project and its hard limit, and the account lingers

#### Scenario: a second converge changes nothing {#deployment/FR-9356/S2}
- **GIVEN** a host the role converged with `lagrange_loop_rehearsal: present`
- **WHEN** the role converges again with the same vars
- **THEN** the play reports `changed=0` and no tool that changes the host runs

### Requirement: `deployment/FR-9357` - the rehearsal seat's slice is capped below the loop's runs

The role SHALL write a drop-in `10-lagrange-rehearsal.conf` for the seat account's system `user-UID.slice` under `lagrange_loop_slice_units` holding `CPUQuota=lagrange_loop_rehearsal_cpu_quota` and `MemoryMax=lagrange_loop_rehearsal_memory_max`, and reload the system manager when it changes. Before any change, the converge SHALL refuse a `lagrange_loop_rehearsal_memory_max` that is not a share of memory below `lagrange_loop_runs_memory_max`.

#### Scenario: the slice carries the caps {#deployment/FR-9357/S1}
- **GIVEN** a host with no rehearsal seat
- **WHEN** the role converges with `lagrange_loop_rehearsal: present`
- **THEN** the seat account's slice drop-in holds `CPUQuota=1600%` and `MemoryMax=15%` and the system manager is reloaded

#### Scenario: a cap at or above the runs slice is refused {#deployment/FR-9357/S2}
- **GIVEN** `lagrange_loop_runs_memory_max` of `45%`
- **WHEN** the role converges with `lagrange_loop_rehearsal_memory_max: 45%`
- **THEN** the converge fails naming `lagrange_loop_runs_memory_max` and no tool that changes the host runs

### Requirement: `deployment/FR-9358` - the rehearsal seat has its own database role and mirrors

The role SHALL make a Postgres login role named for the seat account with `CONNECTION LIMIT lagrange_loop_rehearsal_connection_limit` (default 40), correcting the limit of an existing role, and database `lagrange_loop_rehearsal_database` owned by it, correcting its owner. It SHALL make a bare repository `NAME.git` under `lagrange_loop_rehearsal_mirrors_dir` for each name in `lagrange_loop_rehearsal_mirrors`, and the directory and every file under it SHALL be owned by the seat account and writable by no one else.

#### Scenario: the role, the database and the mirrors {#deployment/FR-9358/S1}
- **GIVEN** a host with no rehearsal seat
- **WHEN** the role converges with `lagrange_loop_rehearsal: present`
- **THEN** the Postgres role has connection limit 40 and owns `lagrange_loop_rh`, and `lagrange.git` and `rhprod.git` are bare repositories with no group or other write bit

### Requirement: `deployment/FR-9359` - state absent removes the rehearsal seat

With `lagrange_loop_rehearsal: absent`, the role SHALL remove the seat's mirrors and their directory once empty, drop its database and Postgres role, turn its lingering off, stop its slice, remove the account and its slice drop-in, unmount and remove the mount point, remove the fstab line and delete the image, each only when present, so a second removal changes nothing.

#### Scenario: teardown leaves nothing {#deployment/FR-9359/S1}
- **GIVEN** a host the role converged with `lagrange_loop_rehearsal: present`
- **WHEN** the role converges with `lagrange_loop_rehearsal: absent`, and then again
- **THEN** no account, mount, fstab line, image, slice drop-in, lingering, Postgres role, database or mirror of the seat remains, and the second converge reports `changed=0`
