## ADDED Requirements

### Requirement: `coding-loop/FR-1623` - a held conflict entry the merge drivers resolve is merged and requeued by the lander

After a train forms, for each entry held for a merge conflict the lander SHALL merge the current base into the entry's branch in a scratch worktree of the base clone with every merge driver the repository registers. When the merge leaves no conflict the lander SHALL commit it with the subject `Merge main into BRANCH` through the repository's commit hook, push it to the entry's branch without force, and put the entry back in the queue at its old place with the new head and its options unchanged, writing one land-log row `conflict_merged`. A merge that leaves a conflict SHALL be aborted, leaving the entry held with the paths left; a commit the hook refuses SHALL leave the entry held with the hook's reason. `land: [conflict_merge: false]` SHALL turn this off.

#### Scenario: a bookkeeping conflict is merged and requeued {#coding-loop/FR-1623/S1}
- **GIVEN** a held entry E for branch B that conflicts with the base only in `openspec/changes/archive/INDEX.tsv`, which has a registered driver, and E's options `approve: [c1]`
- **WHEN** the lander runs after a train forms
- **THEN** B's new head is a merge commit descending from E's old head and the base, E is back in the queue at its old place with that head and `approve: [c1]`, and the land log has one `conflict_merged` row

#### Scenario: a code conflict stays held {#coding-loop/FR-1623/S2}
- **GIVEN** a held entry whose conflict is in `lib/a.ex`, which no driver covers
- **WHEN** the lander runs
- **THEN** B is unchanged on the remote, the scratch worktree is gone, and the entry stays held naming `lib/a.ex`

#### Scenario: the switch turns it off {#coding-loop/FR-1623/S3}
- **GIVEN** the entry of S1 and `land: [conflict_merge: false]`
- **WHEN** the lander runs
- **THEN** nothing is merged and the entry stays held

### Requirement: `coding-loop/FR-1624` - a conflict the drivers leave starts one resolver lane per group of entries

Entries held for conflicts that the drivers leave SHALL be grouped so that entries sharing a conflicting path are in one group. Under a grant of kind `lane_start` the steward SHALL start one lane per group, at most `land: [conflict_lanes:]` (2) at once, with a brief generated from the group (the entries, their heads, the base, the paths, and the instruction to keep both sides' intent, prove the merge on the check host and push the branch), and SHALL record the lane. When the lane's report holds its done marker and the pushed head of an entry's branch descends from that entry's held head and from the base the lane started on, the steward SHALL put the entry back in the queue with that head, superseding the held one. A head that does not so descend SHALL open an item `conflict:GROUP` with the reason. Without the grant the steward SHALL open one item `conflict:GROUP` for the orchestrator naming the generated brief's path, and start nothing.

#### Scenario: two entries sharing a path get one lane {#coding-loop/FR-1624/S1}
- **GIVEN** held entries E1 and E2 both conflicting in `lib/a.ex`, entry E3 in `lib/c.ex`, and a `lane_start` grant
- **WHEN** a steward pass runs with a fake lane starter
- **THEN** two lanes start, one for E1 and E2 and one for E3, each with a brief naming its entries, heads and paths

#### Scenario: a done lane's head is requeued by ancestry {#coding-loop/FR-1624/S2}
- **GIVEN** the lane of E3 reporting done with E3's branch at a head descending from E3's held head and the base
- **WHEN** a steward pass runs
- **THEN** E3 is queued with the new head and the held E3 is superseded

#### Scenario: no grant opens one item {#coding-loop/FR-1624/S3}
- **GIVEN** the entries of S1 and no `lane_start` grant
- **WHEN** a steward pass runs
- **THEN** no lane starts and one item `conflict:` opens per group, naming the brief's path
