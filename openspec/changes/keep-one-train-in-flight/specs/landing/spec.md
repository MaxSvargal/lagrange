## ADDED Requirements

### Requirement: `coding-loop/FR-848` - at most one train per repository is in its prepush

A repository SHALL have at most one train in its prepush at a time, an express train of `coding-loop/FR-851` aside. The lander, `mix lagrange.land --batch` and `mix lagrange.land --prepush` or `--train` SHALL take the repository's flight record before they start or wait on a train's prepush, and SHALL release it with the outcome when the prepush ends. A flight record whose process is not alive or whose process start time differs SHALL be removed and taken, as the lander lock of `coding-loop/FR-155` is. A running prepush of a branch under `land: [train_refs:]` (default `["land/", "train/"]`) that no flight record names SHALL count as a hand train in flight. While a flight is live, no other train SHALL start its prepush, and `mix gatehouse.land status` SHALL name the flight, its kind and its branch.

#### Scenario: a second train waits for the first {#coding-loop/FR-848/S1}
- **GIVEN** a train `t1` in its prepush under a live flight record, and two entries in the queue whose settle window has passed
- **WHEN** the lander runs
- **THEN** it starts no prepush, exits 0 naming flight `t1`, and the two entries stay queued

#### Scenario: a hand train counts {#coding-loop/FR-848/S2}
- **GIVEN** no flight record and a running host prepush of branch `land/train14-1124` that the heavy run list shows
- **WHEN** the lander runs with a due queue
- **THEN** it starts no prepush, and `status` names a `hand` flight of `land/train14-1124`

#### Scenario: a dead flight is taken over {#coding-loop/FR-848/S3}
- **GIVEN** a flight record whose pid is not alive and no running train prepush
- **WHEN** the lander runs with a due queue
- **THEN** it removes the record, writes its own and starts one prepush

### Requirement: `coding-loop/FR-849` - lanes green during a flight ride the next train, formed from the whole queue

A lane that turns green while a train is in flight SHALL join the land queue and SHALL NOT start a prepush of its own. When no flight is live, the next train SHALL form when the newest queued entry was queued `settle_s` seconds ago or more, or the oldest `max_wait_s` seconds ago or more, both read from `land:` in `.gatehouse.exs` (defaults 300 and 1200). It SHALL take every queued entry that is not held, oldest first, merged in that order onto the base in a throwaway worktree, and SHALL run one prepush on that merge.

#### Scenario: three lanes during a flight make one train {#coding-loop/FR-849/S1}
- **GIVEN** a live flight and lanes `a`, `b` and `c` enqueued during it, in that order
- **WHEN** the flight ends and the lander runs after `settle_s` has passed since `c`
- **THEN** one train forms holding `a`, `b` and `c` merged in that order, and exactly one prepush starts

#### Scenario: the settle window holds a burst {#coding-loop/FR-849/S2}
- **GIVEN** `land: [settle_s: 300, max_wait_s: 1200]`, no flight, and entries queued 400 and 100 seconds ago
- **WHEN** the lander runs
- **THEN** no train forms, and a run 200 seconds later forms one holding both

#### Scenario: the maximum wait bounds a trickle {#coding-loop/FR-849/S3}
- **GIVEN** the same settings, no flight, an entry queued 1250 seconds ago and one queued 30 seconds ago
- **WHEN** the lander runs
- **THEN** a train forms holding both

### Requirement: `coding-loop/FR-850` - a train holds what fails and requeues what was never judged

An entry whose merge onto the train fails SHALL leave the train and be held with outcome `held`, step `merge` and the conflicting paths named, and the train SHALL go on with the other entries. A red train SHALL hold each of its entries with step `prepush`, the red step and the log path, until `coding-loop/FR-456` is built, after which its bisection SHALL decide which entries are held. A train whose prepush the gate refused before any step ran, or whose base moved under it, SHALL put every entry back in the queue at its old place with its old queued time and record `requeued` with the cause. A held entry SHALL leave the queue and SHALL return only when a new head of its branch is enqueued. The next train SHALL form from the queue without the held entries.

#### Scenario: a conflicting entry is held, the rest go on {#coding-loop/FR-850/S1}
- **GIVEN** queued entries `a`, `b` and `c`, where `b` conflicts with `a` in `lib/x.ex`
- **WHEN** the train forms
- **THEN** the train holds `a` and `c`, `b` is held with step `merge` naming `lib/x.ex`, and one prepush starts

#### Scenario: a red train holds its entries and the next forms from the rest {#coding-loop/FR-850/S2}
- **GIVEN** a train of `a` and `b` whose prepush ends red at step `affected`, and entry `c` queued during its flight
- **WHEN** the flight ends and the lander runs after the settle window
- **THEN** `a` and `b` are held naming `affected` and the log path, and the next train holds `c` only

#### Scenario: a refusal at the door requeues {#coding-loop/FR-850/S3}
- **GIVEN** a train of `a` and `b` whose prepush the gate refused before its first step, and entry `c` queued after them
- **WHEN** the flight ends
- **THEN** the queue reads `a`, `b`, `c` with the old queued times of `a` and `b`, and a `requeued` row names the refusal

#### Scenario: a moved base requeues {#coding-loop/FR-850/S4}
- **GIVEN** a green train of `a` whose landing refuses because the base moved to a commit the train does not contain
- **WHEN** the flight ends
- **THEN** `a` is queued again at its place and a `requeued` row names the moved base

### Requirement: `coding-loop/FR-851` - an express train runs in parallel only with a recorded reason

`mix gatehouse.land express BRANCH... --reason TEXT` SHALL start a train of exactly the named branches beside a live flight, taking them out of the queue, and SHALL record a flight of kind `express` with the reason, the actor and the branches in the land log. It SHALL refuse, starting nothing, when the reason is missing or empty, or when another express flight is live. `mix gatehouse.land status` SHALL print an `express:` line naming a live express flight and its reason. The lander SHALL never start an express by itself.

#### Scenario: an express with a reason runs beside the train {#coding-loop/FR-851/S1}
- **GIVEN** a live queue flight `t1` and a queued entry `fix`
- **WHEN** `mix gatehouse.land express fix --reason "main red on gate step affected"` runs
- **THEN** a second prepush starts for a train of `fix` only, `fix` leaves the queue, the land log holds an `express` row with that reason and the actor, and `status` prints `express:` with the reason

#### Scenario: no reason, no express {#coding-loop/FR-851/S2}
- **GIVEN** the same flight and entry
- **WHEN** `mix gatehouse.land express fix` runs without `--reason`
- **THEN** it exits non-zero naming `--reason`, no prepush starts and `fix` stays queued

### Requirement: `coding-loop/FR-852` - a train runs its entries' approvals and rehearsals once, on the merged train branch

`mix gatehouse.land enqueue` SHALL accept `--approve CHANGE...` and `--rehearse CHANGE...` and keep them in the entry, accepting `--approve` only from an actor the approve command accepts. A formed train SHALL run the approve command once for each change its entries name, in entry order and without repeats, as commits on the train branch after the merges, then one rehearsal of the union of the changes its entries name for rehearsal on the merged train branch, and only then its prepush. A failed approval SHALL hold the entries that named that change and rebuild the train without them; a red rehearsal SHALL end the train as a red train of `coding-loop/FR-850`.

#### Scenario: a change named twice is approved once {#coding-loop/FR-852/S1}
- **GIVEN** entries `a` and `b` that both name `--approve x` and `b` also `--approve y`, and both `--rehearse x`
- **WHEN** the train forms
- **THEN** the train branch holds one approval commit of `x` then one of `y` after both merges, one rehearsal runs naming `x` once on the train branch's head, and then one prepush starts

#### Scenario: a failed approval holds only its entries {#coding-loop/FR-852/S2}
- **GIVEN** entries `a` naming `--approve x` and `b` naming none, where approving `x` fails
- **WHEN** the train forms
- **THEN** `a` is held with step `approve` naming `x`, and the train proves `b` alone

### Requirement: `coding-loop/FR-853` - prepush_runs_per_landed_lane in the delivery vitals

Every prepush a train starts, of kind queue, hand or express, bisection halves and reruns included, SHALL append a `train_proof` row to the land log. The figure `prepush_runs_per_landed_lane` SHALL be the count of `train_proof` rows started in a window over the entries those trains landed in the window, lower is better, and `nil` when no entry landed. `mix gatehouse.land status` SHALL print it for the last 7 days with the number of express trains in them, and the flow group of the delivery vitals SHALL carry it.

#### Scenario: the figure counts reruns {#coding-loop/FR-853/S1}
- **GIVEN** a land log of 7 `train_proof` rows in the window, of trains that landed 18 entries
- **WHEN** `mix gatehouse.land status` runs
- **THEN** it prints `prepush_runs_per_landed_lane 0.39 (7 runs, 18 lanes, 0 express)`

#### Scenario: no landed lane {#coding-loop/FR-853/S2}
- **GIVEN** a land log with 2 `train_proof` rows and no landed entry in the window
- **WHEN** the figure is read
- **THEN** it is `nil` and `status` prints `prepush_runs_per_landed_lane n/a (no landed lane)`
