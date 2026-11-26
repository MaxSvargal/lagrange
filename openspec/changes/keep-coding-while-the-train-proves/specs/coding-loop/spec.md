## ADDED Requirements

### Requirement: `coding-loop/FR-556` - a converged change joins the landing train and its loop ends

When the repository sets `loop: [land: [enqueue: true]]` (default false) and
the watch starts its lander (`land: [auto:]`, `coding-loop/FR-598`), a loop
whose change has every task done SHALL run no finish gate of its own; the
lander's steps (`coding-loop/FR-155`, and `coding-loop/FR-454` once built)
prove the entry. It SHALL run the reviewer and the archive as before,
enqueue the change's branch on the landing queue without waiting for the
lander, record one `queued` event naming the branch, its head and its place
in the queue, release its slot, and end with the outcome `queued`
(`coding-loop/FR-006`), exit code 0. A reviewer that asks for changes SHALL
send them back to the coder as before, and nothing SHALL be enqueued until it
passes. A repository without that setting SHALL keep the finish gate and the
waiting land of today.

#### Scenario: the loop enqueues and ends {#coding-loop/FR-556/S1}
- **GIVEN** a repository with `land: [enqueue: true]` and the lander's start on, and a loop whose change `a` has its last task committed
- **WHEN** the reviewer passes and the archive commit is made
- **THEN** the loop records `queued` for `a` with the branch head, the queue holds one entry for `a`'s branch, no `finish_gate` event and no gate run of `a` are recorded, the loop ends with outcome `queued` and exit 0, and its slot is free before the lander takes the entry

#### Scenario: a queue without proof steps keeps today's finish {#coding-loop/FR-556/S2}
- **GIVEN** a repository without `land: [enqueue: true]`, and the loop of S1
- **WHEN** the loop finishes `a`
- **THEN** it records `finish_gate`, lands through the queue as before, and ends with outcome `converged`

#### Scenario: a reviewer's request blocks the enqueue {#coding-loop/FR-556/S3}
- **GIVEN** the repository of S1, and a reviewer that asks for one change on `a`
- **WHEN** the loop finishes `a`
- **THEN** the request goes to the coder, the queue holds no entry for `a` until a later review passes, and the entry then holds the head after the coder's commit

### Requirement: `coding-loop/FR-557` - an entry the lander returns comes back as a landing repair run

When the lander returns an entry (a cheap-tier red of `coding-loop/FR-455`,
a culprit bisected by `coding-loop/FR-456`, or a merge conflict), the watch
SHALL start a landing repair run on that change's branch, ahead of new starts
of equal priority. Its first task SHALL carry the returned findings, the step
that returned them and the base it was proved on. When it converges, its head
SHALL replace the entry in place (`coding-loop/FR-458`) and the run SHALL end
with outcome `queued`. After `land_repairs` returns of one entry on the same
step (default 2), the steward SHALL take the entry out of the queue, keep the
branch, and list the change, the step and the last findings in its digest
(`coding-loop/FR-368`); no other entry and no loop SHALL wait on it.

#### Scenario: a returned culprit gets a repair run first {#coding-loop/FR-557/S1}
- **GIVEN** a returned entry for change `a` with one failing test on the heavy tier, and a ready change `b` of the same priority
- **WHEN** the watch has one free slot
- **THEN** it starts the repair run of `a` on `a`'s branch, whose first task names the failing test, the step and the base, and `b` waits for the next slot

#### Scenario: a converged repair replaces the entry {#coding-loop/FR-557/S2}
- **GIVEN** the repair run of S1
- **WHEN** it converges with head `h2`
- **THEN** the queue holds one entry for `a` with head `h2` at `a`'s place, and the run ends with outcome `queued`

#### Scenario: the steward drops an entry returned too often {#coding-loop/FR-557/S3}
- **GIVEN** `land_repairs` of 2, and an entry for `a` returned a third time on the heavy tier
- **WHEN** the steward's pass runs
- **THEN** the queue holds no entry for `a`, `a`'s branch still points at its head, the digest holds one entry naming `a`, the heavy tier and its findings, and no repair run of `a` is started

### Requirement: `coding-loop/FR-558` - a dependent starts on its queued dependency

A change whose every unmet dependency (`verification/FR-1293`) has an entry in
the landing queue SHALL be startable. Its run SHALL start from the merge of
those entries' heads onto the base, and its entry SHALL be ordered after
theirs. While a dependency's entry is returned, the dependent's entry SHALL
be held in the queue; its run SHALL go on and end as it would. When the heads
do not merge, the change SHALL stay unstarted with the cause `dependency`,
naming the conflicting files.

#### Scenario: a dependent starts on its queued dependency {#coding-loop/FR-558/S1}
- **GIVEN** change `b` that depends on `a`, and an entry for `a` in the queue with head `h1`
- **WHEN** the watch has a free slot
- **THEN** it starts `b` from the merge of `h1` onto the base, and `b`'s entry, when queued, is ordered after `a`'s

#### Scenario: a returned dependency holds the dependent's entry {#coding-loop/FR-558/S2}
- **GIVEN** entries for `a` and its dependent `b`, and the lander returns `a`
- **WHEN** the lander runs again
- **THEN** `b`'s entry is held, not proved and not returned, and it is proved after `a`'s repaired entry lands

#### Scenario: heads that do not merge leave the dependent unstarted {#coding-loop/FR-558/S3}
- **GIVEN** change `c` that depends on `a` and `b`, whose queued heads conflict in one file
- **WHEN** the watch looks for a change to start
- **THEN** `c` is not started, and its cause is `dependency` naming the file

### Requirement: `coding-loop/FR-559` - a blocked landing holds landing, never coding

While the lander takes no entry (a red base that stops the next landing, no
free heavy seat, a held queue), the watch SHALL keep starting changes and
loops SHALL keep enqueueing. `status` SHALL name the lander's block and the
entries waiting behind it.

#### Scenario: a blocked lander leaves the watch starting {#coding-loop/FR-559/S1}
- **GIVEN** a lander that takes no entry because the base is red, one entry in the queue, and a ready change `d`
- **WHEN** the watch ticks
- **THEN** it starts `d`, and `status` names the red base and the one waiting entry

### Requirement: `coding-loop/FR-560` - `metrics` shows the slot time spent waiting on landing

`mix lagrange.loop metrics` SHALL show per day the slot-minutes loops spent on
a finish gate or a land wait, the landing queue's depth, the entries per
proved train, and the age of the oldest entry, from the loop's events and the
queue's records.

#### Scenario: the landing figures {#coding-loop/FR-560/S1}
- **GIVEN** one day with a loop that recorded `finish_gate` for 40 minutes, two `queued` events, and one train that landed two entries
- **WHEN** `mix lagrange.loop metrics` runs for that day
- **THEN** it shows 40 slot-minutes on a finish gate or land wait, a train of 2 entries, and the queue's depth and oldest entry age at the end of the day
