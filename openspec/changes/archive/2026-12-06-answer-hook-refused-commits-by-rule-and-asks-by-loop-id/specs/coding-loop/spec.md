## ADDED Requirements

### Requirement: `coding-loop/FR-1627` - a hook-refused commit of a run behind its base is merged and committed again by rule

When the repository's hook refuses a loop run's commit and the base branch's head differs from the base the run started on, the runner SHALL merge the current base into the run's worktree holding the checked tree, with the repository's merge drivers, and SHALL run the commit through the hook once more. When that commit passes, the runner SHALL record a rule answer of kind `base_merged_commit` with an audit row naming the old and new base and the first refusal, and SHALL resume the run with no ask. When the merge leaves a conflict, or the second commit is refused, the runner SHALL park the run as `coding-loop/FR-606` says, with an ask naming both refusals or the conflicting paths. When the base has not moved, the runner SHALL park the run as today. `loop: [refused_commit_rule: false]` SHALL turn the rule off.

#### Scenario: a refusal fixed by main resumes the run {#coding-loop/FR-1627/S1}
- **GIVEN** a run started on base A, a hook that refuses a tree lacking file `fix.txt`, and the base moved to B which adds `fix.txt`
- **WHEN** the run commits its task
- **THEN** the run's branch holds a merge of B and the task's commit, the audit row names `base_merged_commit`, A, B and the first refusal, and the run is not waiting

#### Scenario: a second refusal parks with both reasons {#coding-loop/FR-1627/S2}
- **GIVEN** the setup of S1 where B does not add `fix.txt`
- **WHEN** the run commits its task
- **THEN** the run is waiting with an ask naming both refusals, and its kept tree is the merged one

#### Scenario: an unmoved base parks as before {#coding-loop/FR-1627/S3}
- **GIVEN** a run on base A, the base still at A, and a hook that refuses
- **WHEN** the run commits its task
- **THEN** the run waits with the refusal ask of `coding-loop/FR-606` and no merge commit exists

### Requirement: `coding-loop/FR-1628` - `answer` and `decide` take a loop id or a change name for its one waiting run

When the target id given to `mix lagrange.loop answer ID TEXT` or `decide ID` names no run, the command SHALL look the id up as a loop id prefix, then as a change name. With exactly one waiting run found, it SHALL act on that run and print the run id it used; with several it SHALL refuse, changing nothing, and list their run ids; with none it SHALL refuse naming the loop or change and saying that nothing waits. A run id SHALL keep its meaning.

#### Scenario: a loop id with one waiting run is answered {#coding-loop/FR-1628/S1}
- **GIVEN** loop `f893bc41` with one waiting run R
- **WHEN** `answer f893bc41 "merge main and continue" --by orchestrator` runs
- **THEN** R is answered with that text and the output names R

#### Scenario: several waiting runs are listed, not guessed {#coding-loop/FR-1628/S2}
- **GIVEN** change `c1` with waiting runs R1 and R2
- **WHEN** `answer c1 "x"` runs
- **THEN** it exits non-zero listing R1 and R2, and neither run changed
