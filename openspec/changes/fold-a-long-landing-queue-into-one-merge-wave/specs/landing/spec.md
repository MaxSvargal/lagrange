## ADDED Requirements

### Requirement: `coding-loop/FR-957` - a queue of more than two trains forms a wave of every entry that merges clean

When the queue holds more than `wave_over` entries that are not held (`land: [wave_over:]` in `.gatehouse.exs`, default 2) and no flight is live, the lander SHALL form a wave instead of a train. It SHALL trial-merge every such entry onto the base's `main` with `git merge-tree --write-tree`, oldest first, each on the wave's merge so far, take the entries that merge clean into the wave branch in that order, and set aside each entry that conflicts, recording the conflicting paths and the entry whose commits they conflict with. A queue of `wave_over` entries or fewer SHALL form a train as `coding-loop/FR-849` says. The wave SHALL form under the same settle window and flight rules as a train and SHALL NOT take an entry that is held. Hotfix entries SHALL form their own wave by the same trial merge whenever more than one waits: the hotfix wave is checked once by the hotfix check, lands as one move of `main`, and is proved once; an entry set aside from it waits for the next hotfix wave, never for a train.

#### Scenario: seven entries form one wave in queue order {#coding-loop/FR-957/S1}
- **GIVEN** `wave_over` 2 and seven queued entries `e1` to `e7`, where `e3` and `e6` conflict with `e2` in `lib/x.ex` and the others touch separate files
- **WHEN** the lander forms the next unit
- **THEN** one wave forms holding `e1`, `e2`, `e4`, `e5` and `e7` in that order, `e3` and `e6` are set aside naming `lib/x.ex` and `e2`, and no train of a lone entry forms

#### Scenario: a short queue forms a train {#coding-loop/FR-957/S2}
- **GIVEN** `wave_over` 2 and two queued entries that conflict
- **WHEN** the lander forms the next unit
- **THEN** a train forms as `coding-loop/FR-849` and `coding-loop/FR-850` say, and the conflicting entry is held with step `merge`

#### Scenario: the trial merge reads the wave so far {#coding-loop/FR-957/S3}
- **GIVEN** entries `a`, `b` and `c` that each merge clean onto `main` alone, where `c` conflicts with `b` only after `b` is in the wave
- **WHEN** the wave forms
- **THEN** `a` and `b` are in the wave and `c` is set aside naming `b`

#### Scenario: waiting hotfixes land as one wave {#coding-loop/FR-957/S4}
- **GIVEN** three waiting hotfix entries `h1`, `h2` and `h3`, where `h3` conflicts with `h1`, and a check stub that records its calls
- **WHEN** the lander forms the next hotfix unit
- **THEN** one hotfix wave of `h1` and `h2` is checked once and moves `main` once, `h3` is set aside naming `h1`, and no train holds any of them

### Requirement: `coding-loop/FR-958` - entries that conflict go to one merge session with both sides' tasks

For each cluster of set-aside entries that conflict with the same wave entry, the lander SHALL start one merge session of the loop's runner on the wave branch. Its prompt SHALL name the conflicting paths, the heads of both sides, and the task lists (`tasks.md` of the change and the ticked tasks) of every entry in the cluster and of the wave entry it conflicts with. A session that ends with a merge commit on the wave branch that has no conflict marker and whose tree contains both sides' changed files SHALL put its entries in the wave. A session that fails, times out or leaves a marker SHALL hold only its cluster with step `merge-session` and its log path; the wave SHALL go on without them. At most `wave_sessions` sessions SHALL run at once (default 2).

#### Scenario: a cluster is resolved and joins the wave {#coding-loop/FR-958/S1}
- **GIVEN** `e3` and `e6` set aside against `e2`, and a merge session that commits a resolution with no marker
- **WHEN** the session ends
- **THEN** the wave holds `e2`, `e3` and `e6`, and the session's prompt named both sides' tasks and `lib/x.ex`

#### Scenario: a failed session holds only its cluster {#coding-loop/FR-958/S2}
- **GIVEN** two clusters and a session that leaves `<<<<<<<` in one file for the first
- **WHEN** the sessions end
- **THEN** the first cluster is held with step `merge-session` naming the file, the second cluster joins the wave, and the wave proves

#### Scenario: no more than the cap run at once {#coding-loop/FR-958/S3}
- **GIVEN** `wave_sessions` 2 and three clusters
- **WHEN** the wave resolves
- **THEN** a third session starts only after one of the first two ended

### Requirement: `coding-loop/FR-959` - a wave lands as one train with the union of approvals and rehearsals

A wave SHALL run as one train of `coding-loop/FR-852`: the approve command once for each change named by any entry of the wave, without repeats, one rehearsal of the set of `coding-loop/FR-870` over the union, then one prepush. On a red prepush the bisection of `coding-loop/FR-456` SHALL split the wave by entry, a merge-session cluster counting as one entry, prove the halves, land the green half and hold the entry the bisection names. The held entries SHALL leave the queue as `coding-loop/FR-850` says, and the entries not yet judged SHALL be requeued at their old places.

#### Scenario: approvals and rehearsals are the union, once {#coding-loop/FR-959/S1}
- **GIVEN** a wave of three entries that name `--approve x` twice and `--approve y` once, and `--rehearse x` twice
- **WHEN** the wave proves
- **THEN** one approval of `x` and one of `y` follow the merges, one rehearsal names `x` once, and one prepush starts

#### Scenario: a red wave lands its green half {#coding-loop/FR-959/S2}
- **GIVEN** a wave of `a`, `b`, `c` and `d` whose prepush is red because of `c`
- **WHEN** the bisection ends
- **THEN** `a`, `b` and `d` land, `c` is held with the red step and the log path, and no entry is landed twice

### Requirement: `coding-loop/FR-960` - the queue's cost is logged and printed per landed lane

For each landing the lander SHALL append a `queue_cost` row with the entry's queue wait in minutes (its first queued time to the landing), the train or wave that landed it, and the kind of the landing. It SHALL append a `flight` row for every train or wave it forms, landed or not. `mix gatehouse.land status` SHALL print the median queue wait in minutes per landed lane, the trains per landed lane (trains and waves formed, red and requeued ones too, divided by landed lanes), and the count of `superseded` rows written by a person, over the last 24 hours of the log. An entry superseded by the lander itself with the reasons `descendant` or `merged` SHALL NOT count as a hand supersede.

#### Scenario: a figure from a log of two landings {#coding-loop/FR-960/S1}
- **GIVEN** a land log with entries `a` waiting 90 minutes and `b` waiting 30 minutes that landed in one wave, and an earlier train of `b` alone that was requeued
- **WHEN** `mix gatehouse.land status` runs
- **THEN** it prints a median wait of 60, trains per landed lane 1.0 (two trains formed over two landed lanes), and hand supersedes 0

#### Scenario: a hand supersede is counted {#coding-loop/FR-960/S2}
- **GIVEN** one `superseded` row by `orchestrator` and one by `lander` with reason `descendant`, both in the last day
- **WHEN** `status` runs
- **THEN** it prints hand supersedes 1
