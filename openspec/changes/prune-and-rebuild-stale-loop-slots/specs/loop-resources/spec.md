## ADDED Requirements

### Requirement: `coding-loop/FR-743` - a stale take lock is removed, not kept

When a take finds `<pool>/take.lock` abandoned, as `Warm.take_lock/2`
reads it now, it SHALL remove the abandoned file after it has moved it
aside, so no `take.lock.stale-*` file outlives the take that found it.
`mix lagrange.loop gc` SHALL remove every `take.lock.stale-*` file in
each pool it reads and print how many it removed. A lock whose holder
is alive SHALL be left as it is.

#### Scenario: an abandoned lock leaves no file behind {#coding-loop/FR-743/S1}
- **GIVEN** a pool whose `take.lock` names a pid that is not alive
- **WHEN** a loop takes a slot
- **THEN** the take succeeds and the pool holds `take.lock` with the taker's pid and no `take.lock.stale-*` file

#### Scenario: gc removes the old stale files {#coding-loop/FR-743/S2}
- **GIVEN** a pool holding 290 `take.lock.stale-*` files and a `take.lock` held by a live pid
- **WHEN** `gc` runs
- **THEN** it removes the 290 files, prints `removed 290 stale take locks`, and leaves `take.lock` in place

### Requirement: `coding-loop/FR-744` - gc prunes the slots above the pool's size

`mix lagrange.loop gc` SHALL remove each free slot whose number is
above its pool's size, with its owner file, its mark and the worktree
registration in the checkout, and SHALL remove a free pool whose
checkout this host's profile no longer has, which counts as size 0.
It SHALL keep every held slot and every slot inside the size, however
long it has been free. It SHALL print each slot it removed and the
space freed. `gc --dry-run` SHALL print the same list and remove
nothing.

#### Scenario: slots above the size are removed {#coding-loop/FR-744/S1}
- **GIVEN** a pool of size 4 holding slots 1 to 6, slot 6 held by a live loop
- **WHEN** `gc` runs
- **THEN** slot 5 is removed and its worktree is unregistered, slots 1 to 4 and 6 stay, and the output names slot 5 and the space freed

#### Scenario: a pool of a checkout the host no longer has {#coding-loop/FR-744/S2}
- **GIVEN** a pool directory for a checkout absent from the profile, with three free slots
- **WHEN** `gc` runs
- **THEN** the pool directory is removed and the output names it

#### Scenario: a dry run removes nothing {#coding-loop/FR-744/S3}
- **GIVEN** the pool of S1
- **WHEN** `gc --dry-run` runs
- **THEN** it prints slot 5 and its size and every slot stays

### Requirement: `coding-loop/FR-745` - a commit refused on a stale slot build is rebuilt once before the run parks

When the repository's hook refuses a commit the runner makes in a slot
and the hook's output names a build fault of the slot (`redefining
module`, or a manifest or beam path outside the slot), the runner
SHALL rebuild the slot's build cold as `coding-loop/FR-628` does,
record a `prepared` event with source `rebuild` and the reason
`commit refusal`, and make the same commit once more. A commit that
then passes SHALL go on as a passed commit. A second refusal SHALL
park the run as `coding-loop/FR-606` says and mark the slot unhealthy
as `coding-loop/FR-630` does. A refusal that names no build fault
SHALL park at once as now. The rebuild SHALL run at most once per run
and tree.

#### Scenario: a stale build clears after the rebuild {#coding-loop/FR-745/S1}
- **GIVEN** a slot whose commit hook refuses with `redefining module Lagrange.Loop.Gc`, and a rebuild after which the hook passes
- **WHEN** the runner commits the task
- **THEN** one `prepared` event has source `rebuild`, the commit is made, and the run does not park

#### Scenario: a second refusal parks and marks the slot {#coding-loop/FR-745/S2}
- **GIVEN** the same refusal before and after the rebuild
- **WHEN** the runner commits the task
- **THEN** the run parks with the hook's reason and the slot holds an unhealthy mark naming the run

#### Scenario: a refusal on the code parks at once {#coding-loop/FR-745/S3}
- **GIVEN** a hook that refuses with a format finding in the task's file
- **WHEN** the runner commits the task
- **THEN** the run parks with no rebuild

### Requirement: `coding-loop/FR-746` - a slot changes hands only when its turn is gone

A slot SHALL count as held while its owner file names a loop, or while
any process of its owner's loop unit or turn still runs with its
working directory in the slot, whatever the store says of the loop.
`gc` and the slot's return SHALL leave such a slot held and log
`slot N is in use by PID`. Before each turn and each commit, the runner
SHALL read the slot's owner file, and a run that finds another loop's
id there SHALL end `failed` with the reason `slot N was taken by
LOOP`, keep its tree under its ref and touch nothing in the slot.

#### Scenario: gc keeps a slot whose turn runs {#coding-loop/FR-746/S1}
- **GIVEN** a slot whose owner loop the store has ended while a turn process still runs in the slot
- **WHEN** `gc` runs
- **THEN** the slot stays held and the log names the process

#### Scenario: a run that lost its slot stops {#coding-loop/FR-746/S2}
- **GIVEN** a run whose slot's owner file names another loop
- **WHEN** the runner is about to commit
- **THEN** the run ends `failed` with `slot N was taken by <loop>`, its tree is kept under its ref, and the slot's files are unchanged
