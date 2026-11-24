## Context

The land queue of `coding-loop/FR-155` lives under the repository's
common git directory and one lander drains it, an entry at a time, each
with its own gate (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:150`
and `:230`). The approved changes this one depends on add the pieces of a
train: the batch proof and bisection (`coding-loop/FR-454` to `FR-459`),
the lander started by the watch and the `train/` intake (`coding-loop/FR-598`,
`FR-599`), the one-command landing of a host-proven train and a cadence
(`coding-loop/FR-649`, `FR-650`), and loops that keep coding while a
train proves (`coding-loop/FR-556` to `FR-559`). None says how many
trains may be in their prepush at once, nor when the next one forms.

The orchestrator's daemon `~/orch/trainq.sh` keeps the owner's rule by
hand: entry files in a queue directory, a flight directory, a `ps` probe
for a hand-run train script, `SETTLE=300` and `MAXWAIT=1200` seconds, a
merge loop that holds a conflicting entry with its unmerged paths, a
close step that lands, requeues or holds by the train's last log line,
and an `express` verb that starts a second train and logs it. Each
decision below is that script's behaviour moved into the lander.

## Goals / Non-Goals

Goals: one train per repository in its prepush, the next train formed
from the whole queue, nothing lost on a conflict, a red, a refusal or a
moved base, a recorded exception, the train's approvals and rehearsals
run once, and a figure that shows whether batching pays. Non-goals: the
proposal's.

## Decisions

### D1. The flight record

`Gatehouse.OpenSpec.Land.Flight` keeps `flight.json` beside the queue
(`Store.dir/1`): `name`, `branch`, `kind` (`queue`, `hand` or `express`),
the entries' branches and heads, the pid and process start time of the
process that waits on the prepush (the lock form of `coding-loop/FR-155`),
`started`, and for an express its `reason` and actor. `take/2` creates it
only when no live non-express flight exists, as the lander lock does, and
returns `{:busy, flight}` otherwise; `release/2` removes it and appends a
`flight_ended` row to the land log with the outcome. The lander, `mix
lagrange.land --batch` and `mix lagrange.land --prepush`/`--train` take it
before they start or wait on a prepush.

A train started by other means counts too. `live/1` also reads the heavy
runs of the repository the host lists (the heavy queue of
`queue-heavy-runs-and-wait-on-them-by-id`, through the seat of
`coding-loop/FR-454`) and treats a running prepush of a branch under
`land: [train_refs:]` (default `["land/", "train/"]`) that no record names
as a `hand` flight. The stopgap's `ps` probe for `lgtrain.sh` is the same
rule on one machine; the run list is the same on any host.

Rejected: a second lock file. The flight is a train, not a process; the
lander may exit while the host still proves, and the record must outlive it.

### D2. Forming the next train

With no live flight and a non-empty queue, `Gatehouse.OpenSpec.Land.Train.due?/3`
is true when the newest entry was queued `settle_s` or more ago, or the
oldest `max_wait_s` or more ago (`./.gatehouse.exs`
`land: [settle_s: 300, max_wait_s: 1200]`, the stopgap's values; defaults
the same). The settle window lets a burst of hand-backs ride together; the
maximum wait bounds a steady trickle. `coding-loop/FR-650`'s
`cadence_hours` stays the outer bound that opens an inbox item.

A due train takes every queued entry that is not held, in queue order
(oldest first, the ranks of `coding-loop/FR-459` when built), into a
throwaway worktree on the base and merges them in turn. Where
`coding-loop/FR-457`'s K is built, it sets the halves a bisection
proves, not the train's intake: the owner's rule puts every queued lane
on the next train. This is the one place the change departs from an
approved text; the person decides it when approving (Open Questions).

A lane that turns green while a train flies is enqueued as today
(`mix gatehouse.land enqueue`, the `train/` intake, a converged loop's
enqueue of `coding-loop/FR-556`) and waits; nothing starts a proof for it.

### D3. Holds and requeues

- Merge conflict: `git merge` of an entry onto the train fails; the
  lander aborts that merge, writes a `held` outcome with step `merge` and
  the paths `git diff --name-only --diff-filter=U` names, and goes on
  with the next entry. A train of no entry ends without a flight.
- Red train: the prepush is red. Before `coding-loop/FR-456` is built,
  every entry of the train is held with step `prepush`, the red step and
  the log path. Once it is built, the lander bisects and holds only the
  culprit. The next train forms from the queue without the held entries.
- Refusal at the door or a moved base: the gate refused to admit the run
  (load or seat, before any step ran) or the base moved under the train
  (`coding-loop/FR-649/S4`). The entries go back to the queue at their old
  places with their old `queued` stamps, so the maximum wait still counts
  from their first queueing; the outcome row is `requeued` with the cause.
- A held entry leaves the queue; a new head of its branch enqueued later
  (`coding-loop/FR-458`) puts it back at the end. Its owner and inbox item
  hear of it as a returned entry does (`coding-loop/FR-557`, `FR-599/S2`).

The stopgap tells a refusal from a red by grepping the train's log; here
the gate's exit and step rows decide, which the heavy run already records.

### D4. The express train

`mix gatehouse.land express BRANCH... --reason TEXT` takes a flight of
kind `express` beside the live one, merges and proves exactly the named
branches (taken out of the queue if queued) and lands them as a train
does. It refuses with no `--reason` or an empty one, and refuses while
another express is live. The flight row keeps `reason`, the actor
(`GATEHOUSE_ACTOR`, else the git user) and the branches; `status` prints
an `express:` line for a live one; the land log keeps it; the figure of
D6 counts its runs and prints the express count beside the figure. The
lander never starts an express by itself.

### D5. Approvals and rehearsals once

`mix gatehouse.land enqueue` takes `--approve CHANGE...` and `--rehearse
CHANGE...`, kept in the entry (the stopgap's `APPROVE` and `REHEARSE`).
`--approve` is accepted only from an actor the approve command itself
accepts; the train runs the approve command for each named change once,
in entry order, deduplicated, as commits on the train branch after the
merges, then one rehearsal (`lagrange-rehearse` through the loop host, as
the stopgap does) of the union of the `--rehearse` changes on the merged
train branch, then the prepush. A failed approval holds the entries that
named that change and rebuilds the train without them; a red rehearsal is
a red train (D3).

### D6. `prepush_runs_per_landed_lane`

Every prepush a flight starts appends a `train_proof` row to the land log
(train name, kind, run id, started, exit). `Land.figure(:prepush_runs_per_landed_lane, window)`
is the count of `train_proof` rows started in the window over the entries
landed by those trains in the window; `nil` with no landed entry. `mix
gatehouse.land status` prints it for 7 days with the express count; the
vitals flow group of `print-the-delivery-vitals-and-alert-on-thresholds`
reads the same function. Lower is better: one proof for many lanes is the
goal, reruns and bisection halves count against it.

## Risks / Trade-offs

- A bigger train is likelier red (5 of 7 runs on 2026-11-24 were red, all
  but one at `affected`). Until bisection is built a red holds every
  entry; the orchestrator re-enqueues the innocent ones by hand, as today.
  Task 2.2 builds the hold so bisection replaces only its red branch.
- A settle window adds up to 300 s before a train forms; against prepush
  runs of 25 to 98 minutes it is small, and the maximum wait bounds it.
- The hand-flight probe depends on the host's run list. Where it cannot
  be read, the flight is not taken and `status` says `hand trains: unknown`
  instead of assuming none.

## Open Questions

- D2 lets a train exceed `coding-loop/FR-457`'s K of 8. The owner's rule
  reads as "everything queued"; a person confirms or caps it when
  approving this change.

## Evidence

MEASURED 2026-11-24 by this agent (dev2 on 130.17.17.61), from the
orchestrator's train logs in `~/orch` and Lagrange origin/main 61469e52a.
Start times are the `try 1 start` lines (UTC) of each `trainN-1124.out`;
ends are the log's last write (its `exit=` line). Local times +0300.

| run | log | start | end | minutes | exit |
|---|---|---|---|---|---|
| 12b try 1 | `train12b-1124.out.red1` | 10:45:55 | 12:17:32 | 91.6 | 1, `affected` |
| 12b try 2 | `train12b-1124.out.red2` | 12:17:33 | 13:34:03 | 76.5 | 1, `affected` |
| 12b try 3 | `prepush-train12b-1124.log` | 13:37:07 | 14:01:57 | 24.8 | 0, landed f93c3ab85 |
| 13 try 1 | `prepush-train13-1124.log.red1` | 14:38:57 | 15:24:47 | 45.8 | 1, `affected` |
| 13 try 2 | `prepush-train13-1124.log` | 15:32:47 | 16:09:45 | 37.0 | 0, landed 61469e52a |
| 14 try 1 | `prepush-train14-1124.log.red1` | 16:35:24 | 16:43:00 | 7.6 | 1, `affected` and 9 skipped |
| 14 try 2 | `prepush-train14-1124.log` | 16:53:03 | 18:30:58 | 97.9 | 1, `affected` |

- 7 prepush runs, 381.3 minutes of gate host time, 5 red (319.5 minutes),
  2 green (61.8 minutes); the runs did not overlap. The median run took 45.8
  minutes.
- Landed: train 12b merged 6 branches onto main (first-parent merges of
  526adf831..f93c3ab85, with 9 approvals), train 13 merged 12
  (f93c3ab85..61469e52a, 23 approvals), train 14 one lane (`lane/lghost-1124`)
  and is not landed. 18 lanes landed for 7 runs:
  `prepush_runs_per_landed_lane` = 0.39.
- Gaps between flights spent building the next train by hand: 36 minutes
  (14:01:57 to 14:38:57, the approvals of train 13 ran 14:14 to 14:30),
  26 minutes (16:09:45 to 16:35:24) and 10 minutes (16:43:00 to 16:53:03).
- The orchestrator then planned trains 15 to 19 as five more separate
  prepush runs (the orchestrator's account, no log), until the owner asked
  to fold them into one. `~/orch/trainq.sh` (copy read: `~/orch/trainq-ref.sh`,
  5469 bytes) started as a daemon at 15:33:39Z (`~/orch/trainq/events.log`)
  and was paused (`~/orch/trainq/pause`) when this draft was written.
- On the base, the lander proves each entry alone:
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:239`
  (`Steps.gate` inside `land/4`), and the watch starts no lander:
  `packages/lagrange_loop/lib/lagrange/loop/watch.ex:83` is the only land
  call of `tick/2`. `./.gatehouse.exs` has no `land:` key yet.
