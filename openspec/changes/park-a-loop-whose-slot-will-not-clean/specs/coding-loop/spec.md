## ADDED Requirements

### Requirement: `coding-loop/FR-825` - a slot the runner cannot switch or clean parks the loop and is set aside

When `Worktree.create/5` or `Worktree.checkout/4` returns `{:error, reason}` for a loop's start, the runner SHALL NOT store it as the loop's worktree. It SHALL record a `slot_failed` event with the slot path, the git step, its exit status and the first 20 lines of its output, end the loop `waiting`, and open one inbox item keyed `slot_failed:<slot>` whose reason names every path git printed after `failed to remove`. A slot whose switch failed SHALL be set aside with a `<slot>.unusable` file holding those lines; `Slot.wait/3` SHALL NOT hand out a set-aside slot, and `gc` SHALL list each one and remove its file once `Slot.switch/3` of it succeeds. A reset or clean of a running loop's worktree that fails SHALL park the run with the ask `the runner could not clean the worktree:` and the output's first lines, and SHALL set the slot aside, instead of raising.

#### Scenario: a clean refused by a read-only directory parks the loop {#coding-loop/FR-825/S1}
- **GIVEN** a pool of one slot holding an untracked directory `priv/.collections.1-1` with mode 0555 and a file inside it
- **WHEN** a loop starts and takes the slot
- **THEN** the loop ends `waiting`, a `slot_failed` event holds status 1 and a line with `failed to remove`, an inbox item `slot_failed:<slot>` names `priv/.collections.1-1`, and the loop row's worktree is not set

#### Scenario: the next loop does not take a set-aside slot {#coding-loop/FR-825/S2}
- **GIVEN** the pool of S1 after the failed start, with a second, clean slot added
- **WHEN** a second loop starts
- **THEN** it takes the second slot and runs, and the first slot still has its `.unusable` file

#### Scenario: gc returns a slot that switches again {#coding-loop/FR-825/S3}
- **GIVEN** the set-aside slot of S1 after its directory is given mode 0755
- **WHEN** `gc` runs
- **THEN** it lists the slot, its switch succeeds, the `.unusable` file is gone, and the next loop may take the slot

#### Scenario: a failed clean of a running loop parks the run {#coding-loop/FR-825/S4}
- **GIVEN** a running loop whose commit the repository's hook refuses (`coding-loop/FR-606`) and whose worktree holds the read-only directory of S1
- **WHEN** the runner keeps the checked tree and cleans the worktree
- **THEN** the run is parked with an ask beginning `the runner could not clean the worktree:`, the loop process does not raise, and the slot is set aside
