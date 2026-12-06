## ADDED Requirements

### Requirement: `coding-loop/FR-2067` - a branch holding commits main lacks is named to its owner

The steward pass SHALL open one inbox item for each remote branch, other than `main`, `green` and `archive/*`, that
holds at least one commit `git cherry` against `main` marks as not held, whose tip is more than a day old, and that
has no claim ref, no loop run and no lane worktree naming it. The item SHALL be keyed by branch and tip, addressed to
the branch's owner, and SHALL name the branch, the subjects of the unheld commits and the answers land, keep and
drop. It SHALL close when `main` holds the commits, the tip moves or a loop opens on the branch. The pass SHALL
change no ref.

#### Scenario: a day-old branch with a commit main lacks opens an item {#coding-loop/FR-2067/S1}
- **GIVEN** `orch/pin-1` holds one commit `main` lacks, its tip is two days old, and nothing names it
- **WHEN** the steward pass runs
- **THEN** one inbox item keyed by `orch/pin-1` and its tip names the commit's subject and is addressed to its owner

#### Scenario: a cherry-picked copy or a young tip stays silent {#coding-loop/FR-2067/S2}
- **GIVEN** a branch whose commit `main` holds as a cherry-pick, and a branch with a commit `main` lacks pushed an hour ago
- **WHEN** the pass runs
- **THEN** neither opens an item

#### Scenario: an open loop or lane keeps a branch silent {#coding-loop/FR-2067/S3}
- **GIVEN** a branch with unheld commits and a claim ref naming it, and another with a lane worktree on it
- **WHEN** the pass runs
- **THEN** neither opens an item

#### Scenario: the item closes when the work lands {#coding-loop/FR-2067/S4}
- **GIVEN** an open item for `orch/pin-1`
- **WHEN** `main` takes the commit and the pass runs again
- **THEN** the item is closed and no ref changed in either pass
