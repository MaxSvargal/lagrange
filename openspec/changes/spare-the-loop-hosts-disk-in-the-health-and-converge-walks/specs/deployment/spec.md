## ADDED Requirements

### Requirement: `deployment/FR-2635` - the share walk does not enter a deep directory that is already shared

The `loop_host` role's sharing task (`deployment/FR-414`) SHALL apply the unshared test to every entry the account owns
at most three levels below the shared directory. It SHALL NOT enter a directory three or more levels below the shared
directory that is in the loop group, is set-group-ID and has every group bit its owner has; a directory below that one
SHALL NOT be read. A directory deeper than two levels that fails any of those SHALL be entered, repaired and walked as
before. The guard and each repair SHALL skip the same directories, so a converge on a settled host reads the top three
levels and the directories that are not shared.

#### Scenario: a settled deep directory is not entered {#deployment/FR-2635/S1}
- **GIVEN** a converged host with pool users and, below the checkout, a directory `a/b` in the loop group with mode `2775` holding a file `c` of mode `0644`
- **WHEN** the loop play converges
- **THEN** `c` keeps mode `0644`, and the sharing task reports `ok`

#### Scenario: an unshared deep directory is entered and repaired {#deployment/FR-2635/S2}
- **GIVEN** the host of S1 where `a/b` has mode `0755`
- **WHEN** the loop play converges
- **THEN** `a/b` has mode `2775`, `c` has mode `0664`, and the sharing task reports `changed`

### Requirement: `deployment/FR-2636` - a lane-gate claim-lock waiter backs off

A waiter of the lane-gate claim lock (`deployment/FR-1939`) that finds the lock held SHALL nap between tries, the first
nap 0.1 s, each next one twice the last up to 2 s, each with a random extra of up to half its length. It SHALL give up
with the busy exit of `deployment/FR-1939` once 360 s have passed since its first try.

#### Scenario: a waiter on a held lock naps longer each try {#deployment/FR-2636/S1}
- **GIVEN** a claim lock held by a live process for about 6 s, and a `sleep` on `PATH` that logs each nap while the lock names that process
- **WHEN** a bundle arrives for `precommit`
- **THEN** the entry runs the gate once the lock is free, it logged at most 10 naps, the first under 0.2 s and none over 3 s, and each nap below 2 s is followed by a longer one

### Requirement: `deployment/FR-9365` - the health jobs of the loop host read only what changed

`lagrange-agent-share-access` SHALL keep a stamp per session tree under its run directory, taken before a walk and
kept only when every grant of the tree succeeded. A tree with no stamp, or whose last whole walk is a day old, SHALL
get the whole walk; any other pass SHALL touch only the directories and files changed since the stamp. The collector
SHALL count the commits of a loop checkout that its mirror lacks (`deployment/FR-2767`) again only when its `HEAD` or a
ref under `refs/remotes/origin` moved. With `LAGRANGE_MIX_COMMITTED=1`, `lagrange-mix` SHALL run the loop's own VM on
the tree of `HEAD` and SHALL NOT read the work tree. The health pass SHALL set it and SHALL run at
IOSchedulingClass=idle, and its timer SHALL start it `lagrange_health_every` after its last run ended. The tag `health`
of the loop play SHALL select the health pass, the disk keeper and the `mix` shim alone, beside the `always` tasks. On
a host with no check host that still has the `mix` shim of an earlier converge, the converge SHALL write the shim of its
own commit there, and SHALL make none where there is none.

#### Scenario: a later grant touches only what changed {#deployment/FR-9365/S1}
- **GIVEN** a session tree one pass granted
- **WHEN** a pass runs with nothing changed, one after a new directory with a record, one after an old record was written again, one with an account added, and one when the last whole walk is a day old
- **THEN** they touch nothing, the changed directories and the new record, the old record, the added account's whole tree alone, and the whole tree

#### Scenario: a failed grant is tried again {#deployment/FR-9365/S2}
- **GIVEN** a tree whose grant failed
- **WHEN** the next pass runs and `setfacl` works
- **THEN** it grants the whole tree

#### Scenario: an unmoved checkout is not counted again {#deployment/FR-9365/S3}
- **GIVEN** the checkouts of `deployment/FR-2767/S1` and a `git` that logs each call
- **WHEN** the collector runs twice, then once more after a ref of the mirror moved
- **THEN** the second run writes the same lines and runs no `rev-list`, and the third runs one

#### Scenario: the pass does not read the work tree {#deployment/FR-9365/S4}
- **GIVEN** a checkout with staged and untracked files
- **WHEN** `mix lagrange.loop health` runs through `lagrange-mix` with `LAGRANGE_MIX_COMMITTED=1`
- **THEN** no `git add` runs, and the VM runs on the build of the tree of `HEAD`

#### Scenario: the pass is paced from its end at idle I/O {#deployment/FR-9365/S5}
- **GIVEN** the role's variables
- **WHEN** `health.yml` converges
- **THEN** the timer holds `OnUnitInactiveSec=2min` and no `OnUnitActiveSec`, and the service holds `IOSchedulingClass=idle` and `LAGRANGE_MIX_COMMITTED=1`

#### Scenario: the health tag selects the health jobs alone {#deployment/FR-9365/S6}
- **GIVEN** the loop play
- **WHEN** it lists its tasks under `--tags health`
- **THEN** beside the `always` tasks it lists the shim's copy, the health pass and the disk keeper, and nothing else

#### Scenario: a shim left without a check host is renewed {#deployment/FR-9365/S7}
- **GIVEN** a host with no check host, once with no shim and once with an old one, and a host with a check host
- **WHEN** `left_mix.yml` converges under `--tags health`
- **THEN** the first gets no shim, the second gets the shim of the converge's commit, and the third is left to `nobuild.yml`
