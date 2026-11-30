## ADDED Requirements

### Requirement: `coding-loop/FR-598` - the watch starts the lander when the queue holds an entry no one lands

At each tick, when the repository's land queue of `coding-loop/FR-155`
holds an entry without a live owner and no live lander holds its lock, the
watch SHALL start `mix gatehouse.land run` in its own unit, SHALL NOT wait
for it, and SHALL record one `lander_started` event naming the queue's
length. It SHALL start none while a live lander holds the lock, while
every entry has a live owner, or when the repository sets
`land: [auto: false]`.

#### Scenario: a queued entry starts one lander {#coding-loop/FR-598/S1}
- **GIVEN** a queue with one entry of branch `a` and no owner, and a free lander lock
- **WHEN** the watch ticks, and ticks again while the started lander holds the lock
- **THEN** the first tick starts one `mix gatehouse.land run` unit and records `lander_started` with length 1, and the second tick starts none

#### Scenario: no lander when the switch is off {#coding-loop/FR-598/S2}
- **GIVEN** the same queue and `land: [auto: false]`
- **WHEN** the watch ticks
- **THEN** no lander unit starts and no `lander_started` event is recorded

### Requirement: `coding-loop/FR-599` - a branch pushed to the mirror under the intake prefix joins the host's train

For a repository that sets `land: [intake: PREFIX]` (default none), the
watch SHALL at each tick fetch the mirror's heads under `PREFIX`, and for
each head not queued SHALL add a worktree for it under the loop's worktree
root and enqueue it with the change named by the `Change:` trailer of its
newest commit, else by the branch name after `PREFIX`. A new head of a
queued branch SHALL replace its entry in place. After the entry's outcome
is in the land log, the watch SHALL delete the branch on the mirror and
remove its worktree; a returned entry SHALL open one inbox item keyed by
the branch and head, naming the failed step and its first finding.

#### Scenario: a pushed lane is queued and landed {#coding-loop/FR-599/S1}
- **GIVEN** `land: [intake: "train/"]` and a mirror branch `train/x` whose newest commit has `Change: x`
- **WHEN** the watch ticks, the lander lands the entry, and the watch ticks again
- **THEN** the queue held one entry for `train/x` with change `x`, the mirror's `main` holds its merge, and `train/x` and its worktree are gone

#### Scenario: a returned lane opens one item {#coding-loop/FR-599/S2}
- **GIVEN** the same intake and a mirror branch `train/y` whose proof fails at step `prepush` with a test finding
- **WHEN** the lander returns it and the watch ticks twice
- **THEN** one inbox item names `train/y`, its head, step `prepush` and the finding, `train/y` is gone from the mirror, and the second tick opens no second item

### Requirement: `coding-loop/FR-600` - a landing moves green only on a prepush of the exact tree

A landing that pushes SHALL send its merge to the remote's `main` and
`green` in one atomic leased push only when its finish gate was `prepush`
and the merge's tree is the graded head's tree; with any other finish
gate it SHALL push `main` alone and leave `green`. A merge whose tree is
not the graded tree SHALL push nothing and fail the landing with the two
trees named.

#### Scenario: a prepush landing moves both refs {#coding-loop/FR-600/S1}
- **GIVEN** a loop with `push: true`, `finish_gate: "prepush"` and a lane that grades green
- **WHEN** the lane lands
- **THEN** the remote's `main` and `green` both name the merge

#### Scenario: a precommit landing leaves green {#coding-loop/FR-600/S2}
- **GIVEN** the same loop with `finish_gate: "precommit"`
- **WHEN** the lane lands
- **THEN** the remote's `main` names the merge and `green` is where it was
