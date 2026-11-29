## ADDED Requirements

### Requirement: `deployment/FR-524` - a converge shares the checkouts once per account and only the tops of the loop's trees

For an account with pool users (`deployment/FR-264`), the loop play SHALL
run the sharing task once per converge, after all of the account's
repository rows, not once per row. The task SHALL apply the unshared test
of `deployment/FR-414` to every entry the account owns below the directory
that holds the account's checkouts, except below the loop's own trees: the
host profile's root (`_loop` by default) and each `<checkout>.loop`
directory. Below each of those trees it SHALL test only the entries at
most two levels deep, such as a slot pool's directory and each slot's
directory, and SHALL NOT read further down. It SHALL repair only the
entries that fail the test, and SHALL report a change only when it repaired
one, as `deployment/FR-414` says.

#### Scenario: a converged host is read once and changes nothing {#deployment/FR-524/S1}
- **GIVEN** `dev1` with pool users, the repository rows `demo` and `fresh`, and a converged host
- **WHEN** the loop play converges
- **THEN** the sharing task runs once for `dev1`, reports `ok`, and changes no group or mode

#### Scenario: a drifted entry in a checkout is repaired {#deployment/FR-524/S2}
- **GIVEN** the host of S1 and a file of mode `0644` in group `dev1` owned by `dev1` below `demo`'s checkout
- **WHEN** the loop play converges
- **THEN** the file is in the loop group with mode `0664`, the sharing task reports `changed`, and no other entry's group or mode changed

#### Scenario: the inside of a slot is not walked, its top is {#deployment/FR-524/S3}
- **GIVEN** the host of S1 with a slot pool `_loop/slots/demo-1a2b3c4d` holding slot `1`, a file of mode `0644` in group `dev1` at `_loop/slots/demo-1a2b3c4d/1/lib/a.ex`, and the slot directory `1` without set-group-ID
- **WHEN** the loop play converges
- **THEN** `1` is set-group-ID in the loop group, `lib/a.ex` keeps mode `0644` and group `dev1`, and the sharing task reports `changed`

### Requirement: `deployment/FR-525` - a slot handed to a pool user is shared first

When the loop takes a slot (`coding-loop/FR-447`) for a run whose coder
runs as another Unix user than the loop's account, it SHALL, before that
turn starts, apply the unshared test of `deployment/FR-414` to every entry
the account owns in the slot, and give each failing entry the loop group,
the group bits its owner has, and set-group-ID for a directory. The take's
`prepared` event SHALL hold the number of entries it repaired. A take for
a coder that runs as the loop's own account SHALL NOT walk the slot.

#### Scenario: a drifted slot is repaired for a pool user {#deployment/FR-525/S1}
- **GIVEN** a fixture pool whose slot `1` holds a file of mode `0644` and a directory without set-group-ID, both owned by the test's user, and a run whose coder names a pool user
- **WHEN** the loop takes slot `1` for that run
- **THEN** before the coder stub is called, the file has group write and the directory is set-group-ID, and the `prepared` event records 2 repaired entries

#### Scenario: an owner's own run does not walk {#deployment/FR-525/S2}
- **GIVEN** the pool of S1 and a run whose coder runs as the loop's account
- **WHEN** the loop takes slot `1` for that run
- **THEN** the file keeps mode `0644` and the `prepared` event records no repair count

### Requirement: `deployment/FR-526` - a moved checkout's unit restarts before the share

In the loop play, for each repository row, the detach of the checkout
(`deployment/FR-253`), its setup when due, and the restart of a running
unit onto moved code (`deployment/FR-284`) SHALL all run before the
account's sharing task of `deployment/FR-524` starts. The sharing task
SHALL NOT run between a row's detach and that row's restart. A sharing
task that cannot repair an entry SHALL NOT fail the play: it SHALL print a
`warning:` naming the account and the entry, and go on.

#### Scenario: the restart comes before the walk {#deployment/FR-526/S1}
- **GIVEN** `dev1` with pool users, an active unit for `demo`, and a mirror one commit ahead of `demo`'s checkout
- **WHEN** the loop play converges
- **THEN** in the play's task order the restart of `demo`'s unit comes before the sharing task, and the sharing task runs once, after both rows

#### Scenario: a failed share does not hold a restart back {#deployment/FR-526/S2}
- **GIVEN** the host of S1 where `chgrp` of one entry below `demo`'s checkout fails
- **WHEN** the loop play converges
- **THEN** `demo`'s unit was restarted before the sharing task ran, and the play names the entry the share could not repair
