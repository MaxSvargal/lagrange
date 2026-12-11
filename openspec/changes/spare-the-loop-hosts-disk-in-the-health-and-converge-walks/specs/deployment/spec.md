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
