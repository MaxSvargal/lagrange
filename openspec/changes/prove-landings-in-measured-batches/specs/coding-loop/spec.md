## ADDED Requirements

### Requirement: `coding-loop/FR-454` - the queue proves the merge it lands, and a queued lane has no solo full run

For each batch, the lander of `coding-loop/FR-155` SHALL build a throwaway worktree on the current base, merge the batch's entries in order, and run the heavy tier on that merge tree under a seat of `testing/FR-935`; on green it SHALL record the pass as a tree verdict (`testing/FR-1217`) and move the base by the compare-and-swap of `coding-loop/FR-032`. A start of `lagrange-prepush` for a branch that has a queued entry SHALL start no heavy run, SHALL print that the branch is queued for the landing proof, and SHALL exit 0, unless the entry was enqueued with `--solo`. A run whose tree already holds a recorded pass SHALL start no step.

#### Scenario: the merge tree is what is proven {#coding-loop/FR-454/S1}
- **GIVEN** a base that moved after lane A was cut, and A enqueued
- **WHEN** the lander lands A
- **THEN** the heavy run's tree is the merge of A onto the moved base, and the base then holds exactly that tree

#### Scenario: no solo run for a queued lane {#coding-loop/FR-454/S2}
- **GIVEN** a lane with a queued entry
- **WHEN** `lagrange-prepush` starts for its branch
- **THEN** no heavy run starts, the output names the queue, and the exit code is 0

#### Scenario: a solo entry keeps its run {#coding-loop/FR-454/S3}
- **GIVEN** a lane enqueued with `--solo`
- **WHEN** `lagrange-prepush` starts for its branch
- **THEN** a heavy run starts as before

#### Scenario: one full run per landed lane {#coding-loop/FR-454/S4}
- **GIVEN** three green lanes enqueued with K fixed to 1
- **WHEN** the lander lands them
- **THEN** the step runner counts 3 heavy runs in all, not 6

### Requirement: `coding-loop/FR-455` - every entry passes a cheap tier in parallel before it may take a heavy seat

Before an entry may be placed in a batch, the lander SHALL run the checks of the product's `cheap:` list in `.gatehouse.exs` on a throwaway worktree of that entry merged onto the base, in parallel on the light slots of `testing/FR-1208` and never on a heavy seat; the default list SHALL be the format check, compile with warnings as errors, the `openspec` check and the contract and read-only gates (`testing/FR-1115` to `FR-1117`). A failed check SHALL return the entry at once, with the check and its first finding written to the lane's report (`coding-loop/FR-153`). A passed check SHALL be recorded by merge tree and SHALL be dropped when the base moves in a file the entry touches. A check that exceeds its cap in seconds SHALL be `unchecked` and SHALL not return the entry.

#### Scenario: a red cheap check returns at once {#coding-loop/FR-455/S1}
- **GIVEN** an entry whose merge fails the compile-with-warnings check, and a heavy seat held by another batch
- **WHEN** the lander processes the queue
- **THEN** the entry is returned within the cheap tier's time, its report names the check, and the entry never waits for the seat

#### Scenario: the cheap tier overlaps the heavy run {#coding-loop/FR-455/S2}
- **GIVEN** batch 1 in its heavy run and entry B queued
- **WHEN** the lander runs
- **THEN** B's cheap checks run while batch 1 runs, and use no heavy seat

#### Scenario: a moved base drops the pass {#coding-loop/FR-455/S3}
- **GIVEN** entry B with a recorded cheap-tier pass and a landing that changes a file B touches
- **WHEN** the lander next considers B
- **THEN** the cheap tier runs again on the new merge

#### Scenario: a slow check is unchecked {#coding-loop/FR-455/S4}
- **GIVEN** a cheap check whose cap is exceeded
- **WHEN** the tier runs
- **THEN** that check is `unchecked`, and the entry is not returned for it

### Requirement: `coding-loop/FR-456` - entries that passed the cheap tier land K at a time, and a red batch is bisected to its culprit

The lander SHALL take up to K ready entries that passed `coding-loop/FR-455`, in the order of `coding-loop/FR-459`, merge them in one worktree, and run one heavy proof on the merge. An entry that conflicts with another entry of the batch SHALL leave the batch and land in a later one. On green all entries SHALL land in one move of the base. On red the lander SHALL prove the first half then the second down to one entry (`testing/FR-1221`), reusing each half's pass by tree, land the entries that prove green, and return each culprit with the findings of the failing step to its lane's report. A batch of K entries with one culprit SHALL use at most 1 + 2*ceil(log2 K) heavy runs.

#### Scenario: a green batch moves the base once {#coding-loop/FR-456/S1}
- **GIVEN** four ready entries, K = 4, all green
- **WHEN** the lander runs
- **THEN** one heavy run happens and the base moves once to a merge holding all four

#### Scenario: a red batch names its culprit {#coding-loop/FR-456/S2}
- **GIVEN** four ready entries, K = 4, the third red
- **WHEN** the lander runs
- **THEN** the other three land, the third is returned with its findings, and at most 5 heavy runs happened

#### Scenario: a conflicting entry leaves the batch {#coding-loop/FR-456/S3}
- **GIVEN** three ready entries where the second conflicts with the first
- **WHEN** the lander runs with K = 3
- **THEN** the first and third land in one heavy run and the second lands in a later one

### Requirement: `coding-loop/FR-457` - K follows the measured red rate of the heavy tier by an expected-cost formula

The lander SHALL set K, an integer from 1 to 8 and at most the number of ready entries, to the value with the least cost(K), ties to the smaller K, where p is the number of entries returned by a heavy run divided by the number of entries that took a heavy seat, over the last 50 such entries, with entries returned by the cheap tier or for a conflict excluded; q(K) = (1 - p)^K; c(K) = K*p / (1 - q(K)); redruns(K) = min(2K - 1, 1 + 2*c(K)*log2(K)); runs(K) = q(K) + (1 - q(K))*redruns(K); and cost(K) = runs(K) / (K*(1 - p)). With fewer than 10 entries in the window K SHALL be 1. This SHALL replace, for the lander, the batch size sentence of `testing/FR-1221`. `mix gatehouse.land stats` SHALL print p, the window size, K, and for the last 40 heavy runs the seat-minutes per landed entry, the heavy runs per landed entry and the share of seat time spent on reds that ended after 20 minutes or more.

#### Scenario: a high red rate lands one at a time {#coding-loop/FR-457/S1}
- **GIVEN** a window of 50 entries with 15 returned by the heavy tier (p = 0.3) and five ready entries
- **WHEN** K is chosen
- **THEN** K is 1

#### Scenario: K grows as the rate falls {#coding-loop/FR-457/S2}
- **GIVEN** windows with p = 0.2, 0.1 and 0.05
- **WHEN** K is chosen for each
- **THEN** K is 2 for p = 0.2, 3 or 4 for p = 0.1, and 7 for p = 0.05, and K never decreases as p decreases

#### Scenario: a cold window {#coding-loop/FR-457/S3}
- **GIVEN** a window of 9 entries, none returned
- **WHEN** K is chosen
- **THEN** K is 1

#### Scenario: the metrics are printed {#coding-loop/FR-457/S4}
- **GIVEN** a land log with a known set of heavy runs, some red after 20 minutes
- **WHEN** `mix gatehouse.land stats` runs
- **THEN** it prints p, the window, K, seat-minutes per landed entry, heavy runs per landed entry and the late-red share, each equal to the value computed from the log

### Requirement: `coding-loop/FR-458` - a newer sha of a queued lane replaces its entry in place

`mix gatehouse.land enqueue` for a branch that has a queued entry SHALL replace the entry's head sha, keep its sequence number and drop its cheap-tier pass. If the entry is in a batch whose heavy run has not started, the entry SHALL leave the batch and the batch SHALL be rebuilt. If the batch's heavy run is running, the run SHALL continue when it holds other entries and its outcome for the superseded sha SHALL be discarded, and SHALL be cancelled (`deployment/FR-318`) when the superseded entry is its only member; in both cases the new sha SHALL stay queued with the old sequence number.

#### Scenario: replace before the heavy run {#coding-loop/FR-458/S1}
- **GIVEN** entries A and B in a batch not yet running, and A's lane committing again
- **WHEN** the lane enqueues
- **THEN** the batch is rebuilt with A's new head, A keeps its place, and the old sha is never proven

#### Scenario: a running batch of two goes on {#coding-loop/FR-458/S2}
- **GIVEN** A and B in a running heavy proof, and A's lane enqueuing a newer sha
- **WHEN** the run ends green
- **THEN** B lands, A's old sha does not, and A's new sha is queued with its old sequence number

#### Scenario: a running batch of one is cancelled {#coding-loop/FR-458/S3}
- **GIVEN** A alone in a running heavy proof, and a newer sha of A enqueued
- **WHEN** the enqueue is processed
- **THEN** the run is cancelled with exit 130 and A's new sha is queued

### Requirement: `coding-loop/FR-459` - a gate fix and an entry others depend on go first

The lander SHALL order ready entries by rank, then by sequence number: rank 0 for an entry enqueued with `--fixes HEAD` (`gates/FR-011`) or whose changed paths are all gate files listed in `.gatehouse.exs`; rank 1 for an entry whose change is named in `depends_on` of the change of another queued entry, with the entry with most transitive dependents first; rank 2 otherwise. A rank-0 entry SHALL land alone. An entry that a dependent follows SHALL be merged before it in the batch. An entry passed over by 3 batches SHALL be ranked 0 for the next.

#### Scenario: a gate fix jumps the queue {#coding-loop/FR-459/S1}
- **GIVEN** five queued entries and a later entry enqueued with `--fixes HEAD`
- **WHEN** the lander picks the next batch
- **THEN** the fix is the batch, alone

#### Scenario: a dependency lands before its dependent {#coding-loop/FR-459/S2}
- **GIVEN** entry D enqueued before entry C, where C's change is in `depends_on` of D's change
- **WHEN** the lander picks a batch with K >= 2
- **THEN** C is merged before D in the batch, and if K = 1 C lands first

#### Scenario: aging bounds starvation {#coding-loop/FR-459/S3}
- **GIVEN** a rank-2 entry passed over by 3 batches of rank-1 entries
- **WHEN** the lander picks the next batch
- **THEN** that entry is the batch
