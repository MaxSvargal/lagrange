## ADDED Requirements

### Requirement: `coding-loop/FR-848` - at most one train per repository is in its prepush

A repository SHALL have at most one train in flight, from its forming to the end of its landing, an express train of `coding-loop/FR-851` aside. The queue, the flight record and the land log rows SHALL be keyed by the repository, the name in its handback remote's URL, so that a flight of one repository SHALL delay no forming, proof, landing or close of another on the same host, and a record, entry or run of another repository SHALL count for nothing. The lander, `mix lagrange.land --batch` and `mix lagrange.land --prepush` or `--train` SHALL take the repository's flight record before they start or wait on a train's prepush, and SHALL release it with the outcome when the prepush ends. A flight record whose process is not alive or whose process start time differs SHALL be removed and taken, as the lander lock of `coding-loop/FR-155` is. A running prepush of a branch under `land: [train_refs:]` (default `["land/", "train/"]`) that no flight record names SHALL count as a hand train in flight. While a flight is live, no other train SHALL start its prepush, and `mix gatehouse.land status` SHALL name the repository, the flight, its kind, its phase and its branch. A process the lander starts for a train SHALL inherit no lock or other open descriptor of the lander, and a lander started while a train flies SHALL take the lander lock at once and collect that flight.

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

#### Scenario: a RESHER train flies and lands beside a Lagrange train {#coding-loop/FR-848/S4}
- **GIVEN** one host with the repositories `lagrange`, with a train `t1` in its prepush, and `resher`, whose `.gatehouse.exs` sets `land: [proof: :remote, settle_s: 300, max_wait_s: 1200, approve: ["mix", "resher.approve", :change, "--commit"]]` and whose queue holds one settled entry
- **WHEN** the lander passes run for both, and the RESHER prepush ends green
- **THEN** the RESHER train forms, proves on the remote seat and fast-forwards the `resher` mirror's `main` while `t1` is still in its prepush, and no Lagrange pass reads the RESHER record

#### Scenario: a restarted lander does not wait for the train {#coding-loop/FR-848/S5}
- **GIVEN** a lander that started a train's proof and was then stopped by its pid, the proof still running
- **WHEN** a second lander starts
- **THEN** it takes the lander lock at once, names the flight, starts no second proof, and lands the train once the proof ends green

### Requirement: `coding-loop/FR-849` - lanes green during a flight ride the next train, formed from the queue

A lane that turns green while a train is in flight SHALL join the land queue and SHALL NOT start a prepush of its own. When no flight is live, the next train SHALL form when the newest queued entry was queued `settle_s` seconds ago or more, or the oldest `max_wait_s` seconds ago or more, both read from `land:` in `.gatehouse.exs` (defaults 300 and 1200). It SHALL take at most `land: [max_lanes:]` (default 3) entries that are not held: entries that name changes to approve first, then the oldest, and SHALL merge the ones it takes in queue order onto the base in a throwaway worktree, and SHALL run one prepush on that merge. The entries it does not take SHALL stay queued with their queued times and SHALL form the next train.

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

#### Scenario: a train takes three entries, approvals first {#coding-loop/FR-849/S4}
- **GIVEN** `land: [max_lanes: 3]`, no flight, and settled entries `a`, `b`, `c`, `d` and `e` queued in that order, `d` naming a change to approve
- **WHEN** the lander runs
- **THEN** one train forms holding `a`, `b` and `d` merged in that order, and `c` and `e` stay queued with their queued times

### Requirement: `coding-loop/FR-850` - a train holds what fails and requeues what was never judged

An entry whose merge onto the train fails SHALL leave the train and be held with outcome `held`, step `merge` and the conflicting paths named, and the train SHALL go on with the other entries. A red train of more than one entry whose red is the tree's SHALL be split in two halves in queue order, the first half holding the first floor(n/2) entries. The halves of all splits not yet proved SHALL be proved one at a time as the repository's one flight, the half with the fewest entries first and, on a tie, the one whose oldest entry was queued first; a half SHALL form before any queued entry and without the settle window, and no other train SHALL start until the split ends (an express of `coding-loop/FR-851` excepted). A green half SHALL land as a train lands, and the next half SHALL be proved on the moved base. A red half of more than one entry SHALL be split the same way; a red half of one entry is the culprit and SHALL be held with step `prepush`, the red step and the log path. The hold SHALL record the branch and its head. A held culprit MAY be enqueued again at the same head once; an entry whose branch head was held alone twice SHALL NOT join a train, and SHALL be held at forming naming both log paths, until a new head is enqueued. A proof whose tree was already proved SHALL reuse that verdict. A red that is the host's or the base's (the gate's overload verdict, a partition killed with 137, or a step that is also red on the train's base) SHALL rerun the same train once instead of splitting it; a second such red SHALL hold every entry with the cause. Every proof of a split SHALL append its `train_proof` row of `coding-loop/FR-853`. A train whose prepush the gate refused before any step ran, or whose base moved under it, SHALL put every entry back in the queue at its old place with its old queued time and record `requeued` with the cause. An entry SHALL be recorded as landed only after the push of the train's commit to the base branch exited 0 and the remote names that commit; a push refused for a cause other than a moved base SHALL hold the train's entries with step `push` and the remote's last line, and SHALL record no landing. A held entry SHALL leave the queue and SHALL return only when a new head of its branch is enqueued. The next train SHALL form from the queue without the held entries.

#### Scenario: a conflicting entry is held, the rest go on {#coding-loop/FR-850/S1}
- **GIVEN** queued entries `a`, `b` and `c`, where `b` conflicts with `a` in `lib/x.ex`
- **WHEN** the train forms
- **THEN** the train holds `a` and `c`, `b` is held with step `merge` naming `lib/x.ex`, and one prepush starts

#### Scenario: a red train holds its entries and the next forms from the rest {#coding-loop/FR-850/S2}
- **GIVEN** a train of `a` and `b` whose prepush ends red at step `affected`, as does a train of either alone, and entry `c` queued during its flight
- **WHEN** the flight ends and the lander runs after the settle window
- **THEN** `a` and `b` are each held alone naming `affected` and the log path, and the next train holds `c` only

#### Scenario: a refusal at the door requeues {#coding-loop/FR-850/S3}
- **GIVEN** a train of `a` and `b` whose prepush the gate refused before its first step, and entry `c` queued after them
- **WHEN** the flight ends
- **THEN** the queue reads `a`, `b`, `c` with the old queued times of `a` and `b`, and a `requeued` row names the refusal

#### Scenario: a moved base requeues {#coding-loop/FR-850/S4}
- **GIVEN** a green train of `a` whose landing refuses because the base moved to a commit the train does not contain
- **WHEN** the flight ends
- **THEN** `a` is queued again at its place and a `requeued` row names the moved base

#### Scenario: a refused push is no landing {#coding-loop/FR-850/S5}
- **GIVEN** a green train of `a` and a remote whose hook refuses the push of `main`, with `main` unmoved
- **WHEN** the flight ends
- **THEN** `a` is held with step `push` and the hook's line, the land log has no `landed` row for it, and the train's refs stay on the remote

#### Scenario: a red train is split until its culprit is held {#coding-loop/FR-850/S6}
- **GIVEN** queued `a`, `b`, `c` and `d` in one train, `c` red at `sobelow`, and `e` queued during the flight
- **WHEN** the train's prepush is red at `sobelow`
- **THEN** `a` and `b` are proved and land, `c` and `d` are proved on the moved base and red, `c` alone is red and held naming `sobelow`, `d` alone is green and lands, `e` waits until the split ends, and five `train_proof` rows name the train

#### Scenario: an environment red reruns instead of splitting {#coding-loop/FR-850/S7}
- **GIVEN** a train of `a` and `b` whose prepush is red at `deps.audit` and whose base is red at `deps.audit` too
- **WHEN** the flight ends
- **THEN** the same train is proved once more; red again, `a` and `b` are held naming `deps.audit` as the base's red, and no half was proved

#### Scenario: nine lanes with one culprit land eight {#coding-loop/FR-850/S8}
- **GIVEN** `land: [max_lanes: 3]` and nine queued entries, the sixth red at `affected` in any train that holds it
- **WHEN** the lander runs until the queue is empty
- **THEN** eight entries land, the sixth is held alone naming `affected` and its log path, and seven prepushes ran

#### Scenario: a culprit red alone twice is not formed again {#coding-loop/FR-850/S9}
- **GIVEN** an entry held alone at head `h`, enqueued again at `h` and held alone a second time
- **WHEN** it is enqueued a third time at `h`
- **THEN** no train holds it, and it is held at forming naming both log paths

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

`mix gatehouse.land enqueue` SHALL accept `--approve CHANGE...` and `--rehearse CHANGE...` and keep them in the entry, accepting `--approve` only from an actor the approve command accepts. A formed train SHALL run the approve command once for each change its entries name, in entry order and without repeats, as commits on the train branch after the merges, then one rehearsal of the set of `coding-loop/FR-870` on the merged train branch, and only then its prepush. The approve command SHALL be the list `land: [approve:]` of the repository's `.gatehouse.exs` with `:change` replaced by the change (default `["mix", "gatehouse.openspec.approve", :change, "--commit"]`), run with the entry's recorded actor; a command that fails or adds no commit is a failed approval. The rehearsal SHALL run outside the forming step: the pass that starts it SHALL return without waiting, a later pass SHALL collect its exit, and a rehearsal that ended with no exit SHALL requeue the train. A failed approval SHALL hold the entries that named that change and rebuild the train without them; a red rehearsal SHALL end the train as a red train of `coding-loop/FR-850`.

#### Scenario: a change named twice is approved once {#coding-loop/FR-852/S1}
- **GIVEN** entries `a` and `b` that both name `--approve x` and `b` also `--approve y`, and both `--rehearse x`
- **WHEN** the train forms
- **THEN** the train branch holds one approval commit of `x` then one of `y` after both merges, one rehearsal runs naming `x` once on the train branch's head, and then one prepush starts

#### Scenario: a failed approval holds only its entries {#coding-loop/FR-852/S2}
- **GIVEN** entries `a` naming `--approve x` and `b` naming none, where approving `x` fails
- **WHEN** the train forms
- **THEN** `a` is held with step `approve` naming `x`, and the train proves `b` alone

#### Scenario: a product's own approve command {#coding-loop/FR-852/S3}
- **GIVEN** a repository whose `.gatehouse.exs` sets `land: [approve: ["mix", "resher.approve", :change, "--commit"]]` and an entry queued by a person naming `--approve x`
- **WHEN** the train forms
- **THEN** `mix resher.approve x --commit` runs once in the train's worktree with `GATEHOUSE_ACTOR` unset, its commit with `Approved-By: person` is on the train branch, and `mix gatehouse.openspec.approve` does not run

#### Scenario: a rehearsal holds no other repository {#coding-loop/FR-852/S4}
- **GIVEN** a Lagrange train whose rehearsal is still running and a settled RESHER entry
- **WHEN** one pass runs for both repositories
- **THEN** the pass returns while the rehearsal runs, the RESHER train forms, the Lagrange prepush has not started, and a pass after the rehearsal's exit 0 starts it once

### Requirement: `coding-loop/FR-870` - a train computes its rehearsal set on its merged tree

With `land: [rehearsal_set: ARGV]` in the repository's `.gatehouse.exs`, a formed train SHALL run that command in its worktree after its approval commits, outside the forming step, with the base its gate uses and `:out` replaced by a file, and SHALL rehearse the union of the changes the file names and the `--rehearse` changes of its entries, each once; an empty union SHALL start no rehearsal, and without the key the set SHALL be the entries' changes alone. Lagrange's command SHALL name exactly the changes the `loop.rehearsal` step rejects at `--scope all` on that tree, archived ones included, and none when the diff touches no loop accounting file. A command that exits non-zero, ends with no exit, passes its time limit or writes a file without its closing line SHALL hold every entry of the train with step `rehearsal_set` and the last line of its log, and SHALL start no rehearsal and no prepush.

#### Scenario: entries that name nothing are rehearsed {#coding-loop/FR-870/S1}
- **GIVEN** entries `a` with no `--rehearse` and `b` with `--rehearse y`, and a command that writes `x` and `y`
- **WHEN** the train forms
- **THEN** the command runs on the merged head after the approval commits, the pass that starts it returns, one rehearsal runs naming `x` and `y` once each, and then one prepush starts

#### Scenario: no set, no proof {#coding-loop/FR-870/S2}
- **GIVEN** a command that exits 3, one killed before it exits, and one whose file lacks its closing line
- **WHEN** a train forms with each
- **THEN** each train's entries are held with step `rehearsal_set` and the command's last line, and no rehearsal and no prepush starts

#### Scenario: Lagrange names what the step rejects {#coding-loop/FR-870/S3}
- **GIVEN** a merged tree where one lane edits `runner.ex`, another commits with a `Change:` trailer of `c`, a third archives `d` named by its trailer, and an approval commit approves the draft `e`, none with a current record
- **WHEN** the set command runs, and the records it names are then written
- **THEN** it names `c`, `d` and `e`, and `Ops.LoopRehearsal.run/2` at scope `all`, red before, passes after

#### Scenario: no accounting file, no set {#coding-loop/FR-870/S4}
- **GIVEN** the same tree without the edit of `runner.ex`, and an open change with a stale record
- **WHEN** the set command runs
- **THEN** it exits 0 and the file names no change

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

### Requirement: `coding-loop/FR-862` - a landed train leaves no merged ref and no clean worktree behind

After a train's landing is recorded, the lander SHALL delete from the handback remote each ref that flight itself pushed whose commit, read then, is an ancestor of the remote's `main`, each deletion leased on that value, and SHALL remove the train's worktree when it has no changed and no untracked file. It SHALL delete no ref the flight did not push, SHALL keep a ref or worktree that fails its condition and name it once in the land log, and SHALL leave the landing's outcome as it is. The refs of a train that did not land SHALL stay.

#### Scenario: a landed train's refs go, its lanes' stay {#coding-loop/FR-862/S1}
- **GIVEN** a landed train of lane `a` whose flight pushed `train/t1` and `land/t1`, both in `main`, and its clean worktree
- **WHEN** the lander closes the flight
- **THEN** the remote has neither `train/t1` nor `land/t1`, still has `a`, and the worktree is gone

#### Scenario: what main does not contain stays {#coding-loop/FR-862/S2}
- **GIVEN** a landed train whose `train/t2` moved after the landing to a commit `main` does not contain, and whose worktree holds an untracked file
- **WHEN** the lander closes the flight
- **THEN** `train/t2` and the worktree stay, the land log names both, and the entries' outcome is `landed`
