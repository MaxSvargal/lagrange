## ADDED Requirements

### Requirement: `testing/FR-1242` - a step admits lanes as cores and memory free, not from one reading

The lane runner SHALL admit a waiting lane whenever the idle cores, read live through the step, less one for each lane admitted within the settle window and one for that lane, stay at least one above the configured headroom, and live free memory less the reserve and the costs of lanes still starting covers the lane's cost, within the machine cap and the database bound of `testing/FR-901`; one lane SHALL always start when none runs. Free memory SHALL be the lowest of the machine's available memory and the room under each `memory.high` and `memory.max` of the run's own control group and its ancestors. A lane's `--max-cases` SHALL be sized from the idle CPU when that lane starts, not when the step starts. The progress line SHALL name the running lanes apart from the waiting ones and give the idle cores. The step SHALL record its CPU time over its wall time and its seconds with at least the headroom plus one core idle while a lane that could start waited, and SHALL warn when its queued work exceeded the idle cores and the ratio fell below the configured target.

#### Scenario: cores that free mid-step start more lanes {#testing/FR-1242/S1}
- **GIVEN** a step that began with 5 of 16 schedulers idle, one lane running and seven waiting, memory to spare and a headroom of 2
- **WHEN** another step ends and 8 schedulers read idle, while the running lane goes on
- **THEN** five waiting lanes start within one recheck and two wait, as 8 idle less 5 counted leaves 3, and no lane had to end first

#### Scenario: a busy machine admits no more and says so {#testing/FR-1242/S2}
- **GIVEN** one lane running, two waiting, and 1 of 16 schedulers idle
- **WHEN** the progress line prints
- **THEN** no lane starts, and the line names one running lane, two waiting lanes and 1 idle core

#### Scenario: the slice's ceiling binds before the machine's memory {#testing/FR-1242/S3}
- **GIVEN** a run whose control group's parent has `memory.high` of 14 GiB with 12 GiB in use, 20 GiB available on the machine, a reserve of 0 and lanes of 2 GiB
- **WHEN** free memory is read
- **THEN** it reads 2 GiB, and one waiting lane is admitted, not ten

#### Scenario: a lane started later on an idler machine runs more cases {#testing/FR-1242/S4}
- **GIVEN** lane A that starts with 4 schedulers idle and lane B that starts with 12 idle, each with no other lane in the settle window
- **WHEN** both run
- **THEN** B's `--max-cases` is three times A's

#### Scenario: idle cores beside a queue warn the step {#testing/FR-1242/S5}
- **GIVEN** a target of 6 cores, a step of 600 s at 1.7 cores whose lanes waited while 8 cores sat idle for 300 s, and a second step of the same ratio whose queue was empty
- **WHEN** each step ends
- **THEN** the first is `warned` naming its ratio, the target and the 300 idle seconds, and the second records its ratio and does not warn

### Requirement: `testing/FR-1243` - a step's work is one queue, by rank and then longest first

A step's selected test work SHALL be one queue across its packages, ranks and gate tiers, each item the files of one directory and one rank, with no item predicted above the step's share (the predicted total over the machine cap of `testing/FR-901`) unless one file alone is longer. The queue SHALL be ordered by rank (`testing/FR-1073`) and within a rank by predicted time, longest first, and a slot that frees SHALL start the first item that can start. Items of one directory SHALL run side by side, each under a test partition no running item of that directory holds, and only machine-global items SHALL wait for one another. The step SHALL print its predicted wall time at its start and, at its end, its actual wall time against the bound of the larger of the predicted total over the mean admitted lanes and the longest item, times the configured factor, and SHALL warn above it.

#### Scenario: a later rank starts when a slot frees, not when the earlier rank ends {#testing/FR-1243/S1}
- **GIVEN** one package with items of rank 0 (60 s), rank 1 (300 s) and rank 4 (200 s), and three slots
- **WHEN** the step runs
- **THEN** all three items start within one admission of each other, in that order, each under a different test partition, and the step ends near 300 s, not 560 s

#### Scenario: within a rank the longest goes first across packages {#testing/FR-1243/S2}
- **GIVEN** rank `:last` items of 50 s in package A, 400 s in package B and 120 s in package C, and one slot
- **WHEN** the step runs
- **THEN** they start B, C, A

#### Scenario: a large directory is cut to the step's share {#testing/FR-1243/S3}
- **GIVEN** 3000 s of predicted files in one directory, 600 s in another, none longer than 200 s, and a machine cap of 12
- **WHEN** the queue is built
- **THEN** no item is predicted above 300 s, and both directories' items are interleaved by predicted time

#### Scenario: the step reports its wall time against the bound {#testing/FR-1243/S4}
- **GIVEN** a factor of 1.25, a predicted total of 2400 s, a mean of 6 admitted lanes, a longest item of 300 s and a step that ran 900 s
- **WHEN** the step ends
- **THEN** it prints the 900 s actual against the 500 s bound, and it is `warned`

### Requirement: `testing/FR-1244` - each lane's prediction is checked against its run

Each lane SHALL record its predicted and actual wall time, and the next prediction for a directory SHALL be scaled by the median of that directory's last five actual-over-predicted ratios. A file with no recorded time SHALL be predicted at its test count times the median per-test time recorded for its directory, else for the whole store, and never at a fixed constant. A lane whose actual time is more than the configured factor above or below its prediction SHALL be named in the step's output with both times and the files that had no recorded time. `mix gatehouse.durations --predictions` SHALL print, for each directory, the lanes recorded, the median ratio and the share of lanes within the factor.

#### Scenario: a miss past the factor is named {#testing/FR-1244/S1}
- **GIVEN** a factor of 2 and a lane predicted at 154 s that ran 600 s, two of its files without a recorded time
- **WHEN** the step ends
- **THEN** its output names the lane, 154 s, 600 s and the two files

#### Scenario: a file with no row is predicted from its tests {#testing/FR-1244/S2}
- **GIVEN** a new file with 12 tests in a directory whose recorded tests take a median of 250 ms, and a second new file in a directory with no recorded test
- **WHEN** the lanes are predicted
- **THEN** the first file counts 3 s, and the second counts its tests times the whole store's median per-test time

#### Scenario: a directory that runs slow is predicted slower next time {#testing/FR-1244/S3}
- **GIVEN** a directory whose last five lanes ran 3, 3, 10, 3 and 2 times their predictions
- **WHEN** its next lane is predicted at 100 s from its files
- **THEN** the lane is predicted at 300 s

#### Scenario: the report gives each directory's accuracy {#testing/FR-1244/S4}
- **GIVEN** recorded lanes of two directories, one with four of five lanes within the factor
- **WHEN** `mix gatehouse.durations --predictions` runs
- **THEN** it prints that directory with 5 lanes, its median ratio and 80% within the factor

### Requirement: `testing/FR-1245` - the serial work that bounds a run is ranked

`mix gatehouse.durations --serial` SHALL rank the recorded test modules by the seconds each adds to a run's wall time: a module that does not run async by its whole recorded time, an async one by its recorded time over the cases its lanes ran with. Each row SHALL give the file, whether it runs async, its test count, whether its tests share a module fixture, its serial seconds and its share of its directory's serial seconds, and the first line SHALL give the share of all serial seconds held by modules that do not run async. The test step of a gate SHALL print, at its end, the five rows that bounded it most. Neither the report nor the step SHALL change a test or fail a gate.

#### Scenario: sync modules rank by their whole time {#testing/FR-1245/S1}
- **GIVEN** a sync module of 857 s with 31 tests, an async module of 400 s whose lanes ran 8 cases, and a sync module of 626 s with a module fixture
- **WHEN** `mix gatehouse.durations --serial` runs
- **THEN** the rows are 857 s, 626 s (shares a fixture) and 50 s, in that order, and the first line gives the sync share of 1483 of 1533 s

#### Scenario: the step names what bounded it {#testing/FR-1245/S2}
- **GIVEN** a test step whose files ran with recorded times
- **WHEN** the step ends
- **THEN** it prints five rows in the report's order for the files it ran, and its status is the one its lanes gave

#### Scenario: an empty store reports nothing and fails nothing {#testing/FR-1245/S3}
- **GIVEN** a store with no recorded module
- **WHEN** `mix gatehouse.durations --serial` runs
- **THEN** it prints that no module is recorded and exits 0

### Requirement: `testing/FR-1246` - independent container scenarios of a tier run side by side

A tier step SHALL split each tier lane into items by the Molecule scenarios its files name, files that share no scenario in separate items and files that share one in the same item. Items SHALL be admitted under `testing/FR-1242`, each costing its declared per-scenario memory plus a lane's, while the costs of the running items stay within the room under the run's control group ceiling and their count within the turns of `testing/FR-1094`. The step SHALL print the most items it ran at once, the bound that held it there, and its CPU time over its wall time with the container engine's CPU for its scenarios included.

#### Scenario: independent scenarios run together {#testing/FR-1246/S1}
- **GIVEN** five due Molecule files naming five different scenarios, a declared 2 GiB a scenario, lanes of 1 GiB, a reserve of 0, a `memory.high` of 14 GiB with 2 GiB in use and three Docker turns
- **WHEN** the tier step runs
- **THEN** three items run at once, the next starts when one ends, and the step prints 3 and that the Docker turns held it

#### Scenario: files sharing a scenario stay in one item {#testing/FR-1246/S2}
- **GIVEN** two files that both name the `loop_host` scenario and a third that names `cohost`
- **WHEN** the tier lane is split
- **THEN** it gives two items, the two `loop_host` files together

#### Scenario: the slice's ceiling binds {#testing/FR-1246/S3}
- **GIVEN** the files of S1, eight Docker turns and a `memory.high` of 14 GiB with 8 GiB in use
- **WHEN** the tier step runs
- **THEN** two items run at once and the step prints that memory held it

### Requirement: `testing/FR-1247` - a lane's precommit runs on the loop host when the workstation is saturated

With a loop host in `.gatehouse.exs` (`handback: [host:]`), a `mix precommit` that has waited for a local gate slot (`testing/FR-1181`) past the configured wait, or that finds the machine's one-minute load above its cores, SHALL ask the host for a lane-gate seat and, given one, run the gate there on its exact working tree, uncommitted edits included, printing the host's output and exiting with its status. A pass on the host SHALL be imported for that tree (`testing/FR-1111`), so a later local `mix precommit` of the same tree finds it passed. A host that refuses or does not answer SHALL leave the command waiting for its local slot, after one line naming the host's reason. `GATEHOUSE_LOCAL_ONLY=1` SHALL keep every run local.

#### Scenario: a long local wait moves the run to the host {#testing/FR-1247/S1}
- **GIVEN** a configured wait of 60 s, every local gate slot held for 90 s, and a host with a free seat
- **WHEN** a lane runs `mix precommit` with an uncommitted edit
- **THEN** after 60 s it runs on the host on a tree holding that edit, prints the host's output and exits with the host's status

#### Scenario: a pass on the host counts locally {#testing/FR-1247/S2}
- **GIVEN** a precommit that passed on the host for tree T
- **WHEN** `mix precommit` runs again locally on T
- **THEN** it reports T as passed without running its steps

#### Scenario: a busy or absent host leaves the run local {#testing/FR-1247/S3}
- **GIVEN** a host that refuses with its seats taken, and again a host that does not answer
- **WHEN** `mix precommit` asks for a seat
- **THEN** it prints one line naming the reason and runs once a local slot frees

#### Scenario: local only stays local {#testing/FR-1247/S4}
- **GIVEN** `GATEHOUSE_LOCAL_ONLY=1` and the wait of S1
- **WHEN** `mix precommit` runs
- **THEN** it asks no host and waits for its local slot
