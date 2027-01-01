## ADDED Requirements

### Requirement: `testing/FR-12290` - the accounts of a repository share the memory of the runs they sent

`lagrange-lane-run REPO GATE --wait S` SHALL remember the host and id of a run it sent, by REPO, GATE and tree, in one directory of the repository that every account of its group may write whatever the caller's umask, and the same command on the same tree SHALL attach to that run from any of those accounts. Where the directory is another account's and closed to the caller, it SHALL say so in one line that names the directory and SHALL keep the memory in a place of its own account. A run it cannot remember SHALL be named in one line. It SHALL follow a remembered host only when its own settings name that host.

#### Scenario: the memory is open to the group whatever the umask {#testing/FR-12290/S1}
- **GIVEN** a memory directory of mode 0755 and a caller with umask 077
- **WHEN** it sends a run with `--wait 1` that outlives the wait
- **THEN** the directory is group writable with setgid, and the group may read and write the record in it

#### Scenario: a closed memory is said and replaced {#testing/FR-12290/S2}
- **GIVEN** a memory directory the caller may not write
- **WHEN** it sends a run that outlives its wait and then gives the same command again
- **THEN** one line names the directory, and the second call attaches to the run and sends nothing
