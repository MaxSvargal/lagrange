## ADDED Requirements

### Requirement: `deployment/FR-564` - the share finds and repairs in one walk

The loop play's sharing task (`deployment/FR-524`) and the share of a slot
handed to a pool user (`deployment/FR-525`) SHALL each read the tree they
share with one walk. That walk SHALL apply the unshared test of
`deployment/FR-414` and SHALL repair each entry that fails it as soon as
the walk finds it: the loop group, every group bit its owner has, and
set-group-ID for a directory. It SHALL NOT run a separate guard walk before
the repair, SHALL NOT run one walk per kind of repair, and SHALL NOT change
the group, mode or change time of an entry that passes the test. A file
SHALL NOT gain set-group-ID, and a group bit the entry already has SHALL be
kept. The task SHALL report a change only when it repaired an entry, and
SHALL then print the number of repaired entries and at most 20 of their
paths.

#### Scenario: a shared tree is read once and not written {#deployment/FR-564/S1}
- **GIVEN** a converged host with pool users and a `find` wrapper on the account's `PATH` that logs each call
- **WHEN** the loop play converges
- **THEN** the sharing task reports `ok`, the wrapper logged one walk of the shared directory, and no entry's change time moved

#### Scenario: mixed drift is repaired in the same walk {#deployment/FR-564/S2}
- **GIVEN** the host of S1 and, owned by the account below a checkout, a file `0644` in the account's group, a file `0444` in the loop group, a file `0700`, a file `0464`, an executable `0755`, a directory `0755` without set-group-ID, and a file `0664` in the loop group
- **WHEN** the loop play converges
- **THEN** the wrapper logged one walk; the files are `0664`, `0444`, `0770`, `0464` and `0775` in the loop group, the executable has no set-group-ID, the directory is `2775`, the `0664` file's change time did not move, and the task reports `changed` with 5 repaired entries

#### Scenario: a large repair names a bounded sample {#deployment/FR-564/S3}
- **GIVEN** the host of S1 and 50 files of mode `0644` below a checkout
- **WHEN** the loop play converges
- **THEN** all 50 are `0664`, and the task's output names the count 50 and at most 20 paths

#### Scenario: a slot taken for a pool user is read once {#deployment/FR-564/S4}
- **GIVEN** a fixture pool whose slot `1` holds a file of mode `0644` and a directory without set-group-ID, a `find` wrapper on `PATH` that logs each call, and a run whose coder names a pool user
- **WHEN** the loop takes slot `1` for that run
- **THEN** the wrapper logged one walk of the slot, and the file is `0664` and the directory set-group-ID before the coder stub is called

### Requirement: `deployment/FR-565` - what the loop host runs as the owner writes shared entries

`lagrange-as` SHALL run its command with umask `0002` when the account it
runs as has a primary group of the account's own name, and SHALL leave the
umask as it found it otherwise. On a loop host, every systemd user unit the
`loop_host` role writes for the owner, and every `systemd-run --user` unit
that `lagrange-lane-gate`, `lagrange-prepush`, `lagrange-rehearse` or the
Gatehouse heavy-run queue starts, SHALL run with `UMask=0002`. A converge
that ran the checkout's setup on a host whose shared directories are
set-group-ID SHALL then find nothing to repair in what the setup wrote.

#### Scenario: an account with its own group runs with umask 0002 {#deployment/FR-565/S1}
- **GIVEN** a caller with umask `0022` and an account whose primary group has the account's name
- **WHEN** `lagrange-as -n` runs `sh -c umask` as that account, and again without `-n`
- **THEN** both print `0002`

#### Scenario: an account in a shared primary group keeps the given umask {#deployment/FR-565/S2}
- **GIVEN** a caller with umask `0022` and an account whose primary group has another name
- **WHEN** `lagrange-as -n` runs `sh -c umask` as that account
- **THEN** it prints `0022`

#### Scenario: every unit a loop host starts for the owner sets the umask {#deployment/FR-565/S3}
- **GIVEN** a `systemd-run` stub on `PATH` that logs its arguments, and a converged fixture loop host
- **WHEN** `lagrange-lane-gate` runs a precommit, `lagrange-prepush` and `lagrange-rehearse` each start a run, and the heavy queue starts a ticket
- **THEN** every logged `systemd-run --user` call holds `--property=UMask=0002`, and every unit file the role wrote under the owner's `~/.config/systemd/user` that has a `[Service]` section holds `UMask=0002`

#### Scenario: the setup's output needs no repair {#deployment/FR-565/S4}
- **GIVEN** a converged host with pool users whose mirror moved one commit, so the checkout's setup is due, and a setup stub that writes `_build/x.beam` and `deps/y/z.ex` with the umask it was given
- **WHEN** the loop play converges
- **THEN** both files are group-writable in the loop group, and the sharing task reports `ok`
