## ADDED Requirements

### Requirement: `coding-loop/FR-1621` - a granted hotfix lands a branch before its checks and proves the new base after

`mix gatehouse.land hotfix NAME BRANCH --grant ID --reason TEXT` SHALL land BRANCH on the repository's base branch with no check before it: by fast-forward when the base is an ancestor of BRANCH, else by a merge commit written without a worktree when the merge has no conflict, pushed without force, under the queue lock. It SHALL refuse, changing nothing, a merge with conflicts (naming the paths), a BRANCH already in the base, a caller whose actor is an agent, and a grant ID that the grants table does not hold for the kind `hotfix`. It SHALL write one land-log row `hotfix` with the old and new base, the grant, the reason, what was skipped, the trains in flight and the undo `fix forward`. It SHALL then run the full prepush of the new base on the check host, retrying a refusal (exit 75 or 255, or a mirror that does not yet hold the commit) up to `land: [hotfix_tries:]` (3) times, and SHALL record the outcome `green`, `unproven` or `red`. A `red` SHALL open one inbox item `fixforward:NAME` for the orchestrator naming the red steps and tests; an `unproven` SHALL open `hotfix_unproven:NAME`; no outcome SHALL revert the landing. Each entry held red whose every failed step is a test step and every failing test is a file the hotfix changed SHALL go back to the queue.

#### Scenario: a fast-forward hotfix lands and its proof is green {#coding-loop/FR-1621/S1}
- **GIVEN** a base at A, BRANCH at B with A its parent, a grant `20` of kind `hotfix`, and a fake check host that answers prepush with exit 0
- **WHEN** `hotfix fix1 BRANCH --grant 20 --reason "main red"` runs as the orchestrator
- **THEN** the base is B, the land log has a `hotfix` row naming A, B, grant 20 and `fix forward`, and the outcome `green` is recorded with no inbox item

#### Scenario: a red proof opens a fix-forward item and keeps the landing {#coding-loop/FR-1621/S2}
- **GIVEN** the setup of S1 with a check host that answers exit 1 naming test `t/a_test.exs`
- **WHEN** the hotfix runs
- **THEN** the base stays B, one item `fixforward:fix1` names the red step and `t/a_test.exs`, and no revert commit exists

#### Scenario: a refused proof is unproven, not red {#coding-loop/FR-1621/S3}
- **GIVEN** a check host that answers exit 75 three times
- **WHEN** the hotfix runs with `hotfix_tries: 3`
- **THEN** the outcome is `unproven`, one item `hotfix_unproven:fix1` opens, and no `fixforward` item

#### Scenario: an agent, a missing grant and a conflict are refused {#coding-loop/FR-1621/S4}
- **GIVEN** a BRANCH whose merge with the base conflicts in `lib/a.ex`
- **WHEN** the hotfix runs as an agent, then with grant `99` that the table lacks, then as the orchestrator with grant `20`
- **THEN** each call exits non-zero naming its cause (the actor, the grant, `lib/a.ex`), and the base and the land log are unchanged

#### Scenario: a held entry red only on tests the hotfix changed goes back {#coding-loop/FR-1621/S5}
- **GIVEN** held entry E red only on test step `test` with failing test `t/a_test.exs`, held entry F red on `credo`, and a hotfix that changes `t/a_test.exs`
- **WHEN** the hotfix lands
- **THEN** E is back in the queue and F stays held

### Requirement: `coding-loop/FR-1622` - a static red is pinned on the entry whose diff holds the files its findings name

When a train of more than one entry is red and every red step is listed in `land: [static_steps:]` (default `format`, `credo`, `openspec.check`, `reachability`), the lander SHALL read the repository paths the red steps' findings name and match them against each entry's own changed files against the train's base. Exactly one entry whose files hold every named path SHALL be held with the step, the findings and the attribution `static`, and the other entries SHALL form the next train at once, ahead of the queue. When no entry or several entries hold them, the plan of `coding-loop/FR-850` SHALL apply. No step SHALL run again for the attribution.

#### Scenario: one entry holds the named file {#coding-loop/FR-1622/S1}
- **GIVEN** a train of entries E1, E2 and E3 red only on `credo` with a finding in `lib/b.ex`, and only E2 changing `lib/b.ex`
- **WHEN** the lander plans the red
- **THEN** E2 is held with step `credo`, the finding and attribution `static`, and E1 and E3 form the next train before any other queued entry

#### Scenario: no or several holders fall back to halves {#coding-loop/FR-1622/S2}
- **GIVEN** the train of S1 where E1 and E2 both change `lib/b.ex`, and then one where none does
- **WHEN** the lander plans each red
- **THEN** each plan is the split of `coding-loop/FR-850`

#### Scenario: a test red is not a static red {#coding-loop/FR-1622/S3}
- **GIVEN** a train red on `credo` and on `test`
- **WHEN** the lander plans the red
- **THEN** no static attribution is made

### Requirement: `coding-loop/FR-1629` - the train bridge's verbs are a tracked table and its retirement is reported

The repository SHALL keep `ops/bridges/trainq.tsv`, one row per verb or behaviour of the orchestrator's train bridge with the requirement id that carries it in the platform and the change that declares it. `mix gatehouse.land bridges` SHALL print each row with the state of that change's tasks (`built` when every task is ticked, `partly`, `not built`, or `none` when no change or spec declares the id) and one last line `retire: yes|no (N of M built)`. `openspec.check` SHALL report a row whose requirement id no change or spec declares.

#### Scenario: the report counts built rows {#coding-loop/FR-1629/S1}
- **GIVEN** a table of three rows whose changes have all, some and none of their tasks ticked
- **WHEN** `mix gatehouse.land bridges` runs
- **THEN** it prints `built`, `partly` and `not built` for them and `retire: no (1 of 3 built)`

#### Scenario: an unknown requirement is a finding {#coding-loop/FR-1629/S2}
- **GIVEN** a row naming `coding-loop/FR-99999`
- **WHEN** `openspec.check` runs
- **THEN** it reports the row with the id and the line number

### Requirement: `coding-loop/FR-1647` - a hotfix that lands while a train gates keeps the train

A hotfix that moves the base while a train gates SHALL NOT void or requeue that train. When the train's gate ends green, the lander SHALL merge the new base into the train's tree; a merge without conflicts SHALL be judged again only on the tests and static steps the hotfix's own changed files select, and the train SHALL land on the new base when that judgment is green. A conflicting merge or a red judgment SHALL requeue the train's entries as before, naming the hotfix.

#### Scenario: a green train lands over a hotfix after a narrow rejudge {#coding-loop/FR-1647/S1}
- **GIVEN** a train of entries E1 and E2 gating on base A, and a hotfix that lands B on A changing only `lib/h.ex` and `test/h_test.exs`
- **WHEN** the train's gate ends green
- **THEN** the train is not requeued, the rejudge runs only the tests `lib/h.ex` and `test/h_test.exs` select, and E1 and E2 land on B

#### Scenario: a conflicting hotfix requeues the train {#coding-loop/FR-1647/S2}
- **GIVEN** the same train and a hotfix whose change to `lib/a.ex` conflicts with E1
- **WHEN** the train's gate ends green
- **THEN** E1 and E2 are back in the queue and the requeue row names the hotfix
