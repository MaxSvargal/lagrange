## ADDED Requirements

### Requirement: `coding-loop/FR-2126` - a tree copy asks for a reflink where the OS has one

A copy of a worktree's `_build` or `deps` for a snapshot, a shadow tree or a repeat SHALL try the flags of the host's
OS in this order: on macOS `-c -p -R`, elsewhere `--reflink=auto -p -R`, and then `-p -R`. It SHALL never put `-c`
first on a host where `-c` means `--preserve=context`.

#### Scenario: Linux asks for a reflink first {#coding-loop/FR-2126/S1}
- **GIVEN** a Linux host and a `cp` on `PATH` that records its flags and succeeds
- **WHEN** a task gate snapshots a worktree
- **THEN** the first and only `cp` call carries `--reflink=auto` and not `-c`

#### Scenario: a file system without reflink still copies {#coding-loop/FR-2126/S2}
- **GIVEN** a `cp` that fails with `--reflink=auto` and succeeds with `-p -R`
- **WHEN** the snapshot runs
- **THEN** the snapshot holds the copy and the gate runs
