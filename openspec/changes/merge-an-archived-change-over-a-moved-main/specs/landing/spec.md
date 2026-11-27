## ADDED Requirements

### Requirement: `coding-loop/FR-658` - a change archived on one side and edited on the other resolves to the archive

When a merge of main into a train, on the host or by the lander, conflicts only in paths under `openspec/changes/NAME/` and exactly one side moved NAME into `openspec/changes/archive/DATE-NAME/`, the merge SHALL remove the open paths, SHALL keep the archived `rehearsal.txt`, SHALL merge the other side's edit of each other file into its archived copy with a 3-way merge whose base is the merge base's text, SHALL print `refresh: resolved NAME to its archive (K files merged)` and SHALL commit. Any 3-way merge that is not clean, or any unmerged path outside such a directory, SHALL fail the merge as before, naming the paths.

#### Scenario: an archived change ticked on main {#coding-loop/FR-658/S1}
- **GIVEN** a train that archived x, and main that ticked task 2.1 in `openspec/changes/x/tasks.md` and rewrote its `rehearsal.txt`
- **WHEN** main is merged into the train
- **THEN** the merge commits, `openspec/changes/x/` is absent, the archived `tasks.md` has 2.1 ticked, and the archived `rehearsal.txt` is the train's

#### Scenario: an unclean edit still refuses {#coding-loop/FR-658/S2}
- **GIVEN** the train of S1 where the train also edited the same line of the archived `tasks.md` differently
- **WHEN** main is merged
- **THEN** the merge fails and names `openspec/changes/x/tasks.md`

### Requirement: `coding-loop/FR-659` - a train starts its prepush on a tree that contains main

Before a lander starts a host prepush for a train, it SHALL fetch the handback remote's main, merge it into the train with the rule of `coding-loop/FR-658`, rehearse the changes whose records the merge made stale, commit the records and push the result, so that the started run's commit contains that main. A conflict the rule does not resolve SHALL stop the start and name the paths.

#### Scenario: main moved after the lanes merged {#coding-loop/FR-659/S1}
- **GIVEN** a train built on main M1, and the remote's main now M2 with an archive commit of y
- **WHEN** the lander starts the prepush
- **THEN** the pushed head contains M2, its records name its tree, and the host run's merge of main is a no-op
