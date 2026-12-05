## ADDED Requirements

### Requirement: `coding-loop/FR-792` - a park names its machine kind

When the runner parks a run with an ask, it SHALL record the ask's kind on the run and on the stream `ask` row as the field `kind`: `harness` when the gate failed and named no step, `base_moved` when the base moved and conflicts with the run's branch, `stale_approval` when the change's contract is approved on the base ref and the run's `HEAD` does not contain that approval, and `agent` otherwise. The kind SHALL be decided from the runner's own facts, not from the ask's text, and the ask's text SHALL be unchanged.

#### Scenario: each machine park carries its kind {#coding-loop/FR-792/S1}
- **GIVEN** three runs: one whose gate exits 1 with no step line and no summary, one whose base conflicts with its branch, and one whose coder parks while the base holds an approval of its change that `HEAD` lacks
- **WHEN** each parks
- **THEN** the stream `ask` rows carry `kind` `harness`, `base_moved` and `stale_approval`, and each run's ask text is the text it had before this change

#### Scenario: a coder's question is an agent park {#coding-loop/FR-792/S2}
- **GIVEN** a coder that parks with a block while the base holds no approval its `HEAD` lacks
- **WHEN** it parks
- **THEN** the `ask` row carries `kind` `agent`

### Requirement: `coding-loop/FR-793` - the steward retries a machine park

The steward policy SHALL accept the action `retry` on `ask` rows whose `kind` the entry's trigger lists. For a run still waiting on that ask, the steward SHALL record a `retry` decision with `decided_by: steward`, which the watch delivers as it delivers an answer: the delivery merges the base into the run's branch and starts the task again with no coder text. Before it records, the steward SHALL test the merge of the current base with the run's branch, read in the loop's checkout and changing nothing there. A merge that conflicts SHALL, for kind `base_moved`, be recorded as the answer that asks the coder to resolve the merge with the base commit named, and SHALL, for any other kind, escalate once. A run whose ask the steward cannot find in its database, or whose checkout it cannot read, SHALL be refused as `cannot read` and escalate once, naming which, until the steward's database and read access reach the loop account that holds the run. A `harness` park whose gated tree equals the tree of the run's base commit, with no new base commit since, SHALL NOT be retried; it escalates once as `base red`. A run no longer waiting on the ask SHALL be skipped without an escalation.

#### Scenario: a harness park is retried on the merged base {#coding-loop/FR-793/S1}
- **GIVEN** a policy entry `retry` for kinds `harness` and `stale_approval`, a run parked with kind `harness` on an edited tree, and a base one commit ahead with no conflict
- **WHEN** a steward pass runs and the watch ticks
- **THEN** the run's branch holds the base commit, a `retry` decision with `decided_by: steward` is recorded, the task starts again with no coder text, and the decision log holds a start and a result row

#### Scenario: a conflicting base move goes to the coder {#coding-loop/FR-793/S2}
- **GIVEN** a run parked with kind `base_moved` whose branch conflicts with the base
- **WHEN** a steward pass runs
- **THEN** the run is answered with the text naming the base and its commit and asking the coder to resolve the merge, and no other run is touched

#### Scenario: the base's own red is not retried {#coding-loop/FR-793/S3}
- **GIVEN** a run parked with kind `harness` whose gated tree is the tree of its base commit, and no new base commit
- **WHEN** two steward passes run
- **THEN** no merge or decision is recorded and the digest holds one `base red` entry for the run

#### Scenario: a run the steward cannot read is refused {#coding-loop/FR-793/S4}
- **GIVEN** a `retry` entry for a repository and a run parked with kind `harness` whose ask is not in the steward's database, and another whose loop checkout the steward cannot read
- **WHEN** a steward pass runs twice
- **THEN** no decision is recorded for either run, and the digest holds one `cannot read` entry per run, naming the ask for the first and the checkout for the second

### Requirement: `coding-loop/FR-794` - retries are bounded per run and per day

The steward SHALL retry one run at most the entry's `limits: [per_run: N]` times (default 2) and one repository at most the policy cap `retries_per_day` times per UTC day. A retry SHALL spend no model turn or token against the turn and token caps. A run past its bound, or a pass past the day's cap, SHALL add one digest entry and one orchestrator item per run, and the run SHALL keep its ask.

#### Scenario: the third retry of a run is not taken {#coding-loop/FR-794/S1}
- **GIVEN** an entry with `per_run: 2` and a run that parks with kind `harness` again after each of two retries
- **WHEN** a third pass finds its new ask
- **THEN** no third merge is made, the run keeps its ask, and one orchestrator item names the run and its two retries

#### Scenario: the day's cap stops retries only {#coding-loop/FR-794/S2}
- **GIVEN** `retries_per_day: 2` and three runs parked with kind `harness`
- **WHEN** a pass runs
- **THEN** two runs are retried, the third keeps its ask with one digest entry naming the cap, and an entry of another action on the same pass still acts

### Requirement: `coding-loop/FR-795` - the watch restarts a change held only by machine parks

At each tick the watch SHALL treat a change whose every waiting run has kind `harness`, `base_moved` or `stale_approval` with retries left as retrying, not as waiting on an answer. It SHALL start the change when a `retry` decision is recorded for its run, and, when the steward is held, is at its cap, or holds no `retry` entry for the repository, once the base moved past the base commit recorded at the park, closing the run's ask as `withdrawn` with the reason `retried on a moved base`. The watch SHALL count these retries by change and task. The wait line of the change and of each dependant SHALL read `retrying (KIND, try N of M)`. A change with any waiting run of kind `agent` SHALL wait as before.

#### Scenario: a held steward does not hold the change {#coding-loop/FR-795/S1}
- **GIVEN** the steward held, a change whose only waiting run has kind `harness` with retries left, and the base moved past the park's base commit
- **WHEN** the watch ticks
- **THEN** the change's loop starts, the run's ask is closed `withdrawn` with the reason `retried on a moved base`, and a dependant's wait line reads `retrying (harness, try 1 of 2)`

#### Scenario: an agent park still waits {#coding-loop/FR-795/S2}
- **GIVEN** a change with one waiting run of kind `harness` and one of kind `agent`, and a moved base
- **WHEN** the watch ticks
- **THEN** the change is not started and its wait line names the agent's ask

### Requirement: `coding-loop/FR-796` - a seat run with no result line is run again here

When a gate ran on a check seat and its output carries no step line and no summary line after the seat's start line, the check SHALL end `environment: :seat_output`, and the runner SHALL run the same check once on the local host before it judges the turn. Only a second red that names no step SHALL park as `harness`. An output that ends `Can't continue due to errors on dependencies` SHALL end `environment: :slot`. An output that carries the line `PostgreSQL connections are not enough for the run` SHALL end `environment: :db_connections`, read before the seat output rule, and the runner SHALL park it as that machine fault without a local rerun.

#### Scenario: a seat output without result lines is run again {#coding-loop/FR-796/S1}
- **GIVEN** a seat check whose output starts with `lane-gate: seat 1 of repo runs tree T`, ends with `Failed: 3 tests` and has no step or summary line, and a local check that names step `precommit`
- **WHEN** the runner judges the turn
- **THEN** the turn is red with the finding of step `precommit` and no harness park is recorded

#### Scenario: a slot with no dependencies is not a harness fault {#coding-loop/FR-796/S2}
- **GIVEN** a check whose output ends `** (Mix) Can't continue due to errors on dependencies`
- **WHEN** it is parsed
- **THEN** its environment is `:slot`
