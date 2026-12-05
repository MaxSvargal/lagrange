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

Goals: one train per repository in its prepush, two repositories side by
side on one host, the next train formed
from the whole queue, nothing lost on a conflict, a red, a refusal or a
moved base, a recorded exception, the train's approvals and rehearsals
run once, no train recorded as landed that did not land, no ref left
behind, and a figure that shows whether batching pays. Non-goals: the
proposal's.

Reuse record: `Gatehouse.OpenSpec.Land.Store` (queue and log, already one
per repository checkout, `packages/gatehouse_openspec/lib/gatehouse/open_spec/land/store.ex:16`),
`Gatehouse.OpenSpec.Land.Lock` (pid and start time, no file descriptor,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/lock.ex:29`),
`Land.Steps.run_step/3` with `land: [proof: :remote]`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:36`),
and the detached start of the heavy queue
(`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:62`). Nothing
new is needed beyond `Land.Flight` and `Land.Train`.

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

**Keyed by repository.** The key is the repository name of the handback
remote's URL (`/srv/git/resher.git` is `resher`), kept as `repo` in the
record, each queue entry and each log row. The directory is the
repository's own (`Store.dir/1`), so `take/2` in RESHER's checkout never
sees a Lagrange record; `live/1` reads only the heavy runs of its own
`repo`, so a RESHER prepush is no hand train of Lagrange. A record or entry
of another `repo` in the directory is refused by name, not read: a checkout
whose handback remote was pointed elsewhere must not land the old queue.
One watch may serve several checkouts; each gets its own pass, and a pass
of one waits for nothing of another.

**No descriptor passes on.** The former's locks stay with the former. The
stopgap held its lock with `flock` on fd 9, and each train it started
inherited the open fd, so a restarted former met a held lock until the
train ended; closing the fd on the train's command alone left it open in
the subshell around it (Evidence). `Land.Lock` is a pid file and leaks
nothing today; the rule binds the new code: the rehearsal, the proof and
the landing start detached with no inherited descriptor, and a lander that
starts while a train flies takes the lander lock at once and collects the
flight it finds. Rejected: ending the child with the lander; a proof of 30
to 90 minutes would be lost with every restart.

### D2. Forming the next train

With no live flight and a non-empty queue, `Gatehouse.OpenSpec.Land.Train.due?/3`
is true when the newest entry was queued `settle_s` or more ago, or the
oldest `max_wait_s` or more ago (`./.gatehouse.exs`
`land: [settle_s: 300, max_wait_s: 1200]`, the stopgap's values; defaults
the same). The settle window lets a burst of hand-backs ride together; the
maximum wait bounds a steady trickle. `coding-loop/FR-650`'s
`cadence_hours` stays the outer bound that opens an inbox item.

A due train takes at most `land: [max_lanes:]` (default 3) queued entries
that are not held, entries that name changes to approve first, then the
oldest (the ranks of `coding-loop/FR-459` when built), into a throwaway
worktree on the base and merges them in queue order
(`Gatehouse.OpenSpec.Land.Train.pick/2` and `form/3`). The entries it does
not take keep their places and queued times and form the next train. The
cap is SCR-002's answer to the first Open Question: trains of 7 to 21
lanes on 2026-11-25 all went red, and three lanes land a clean train in
one proof and a one-culprit train in at most five.

A lane that turns green while a train flies is enqueued as today
(`mix gatehouse.land enqueue`, the `train/` intake, a converged loop's
enqueue of `coding-loop/FR-556`) and waits; nothing starts a proof for it.

### D3. Holds and requeues

- Landed: only after `git push` of the train's commit to the base exited 0
  and `git ls-remote` reads that commit on it. The stopgap printed its
  `ALL-DONE` whatever the push returned.
- Refused push: when the remote's base holds a commit the train does not
  contain, it moved, and the entries are requeued (below); otherwise the
  train is red at step `push` with the remote's last line, and every entry
  is held, for a hook or a permission refuses the next push as well.
- Merge conflict: `git merge` of an entry onto the train fails; the
  lander aborts that merge, writes a `held` outcome with step `merge` and
  the paths `git diff --name-only --diff-filter=U` names, and goes on
  with the next entry. A train of no entry ends without a flight.
- Red train: the prepush is red (SCR-001 and SCR-002,
  `Gatehouse.OpenSpec.Land.Split`). A tree red of more than one entry
  splits in two halves in queue order, the first holding floor(n/2); the
  halves not yet proved go one at a time as the one flight, the fewest
  entries first, on a tie the one queued first, before any queued entry
  and without the settle window. A green half lands; a red half of one
  entry is the culprit, held with step `prepush`, the red step, the log
  path, its branch and its head. A head held alone twice joins no train
  and is held at forming naming both logs, until a new head is enqueued.
  A red of the host or the base (the overload verdict, a partition killed
  with 137, a step red on the base too) reruns the train once, then holds
  every entry with the cause. The next train forms from the queue without
  the held entries.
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
the stopgap does) of the set of D8 on the merged
train branch, then the prepush. A failed approval holds the entries that
named that change and rebuilds the train without them; a red rehearsal is
a red train (D3).

The approve command is the product's: `land: [approve: ARGV]`, a list with
`:change` where the change's name goes, default `["mix",
"gatehouse.openspec.approve", :change, "--commit"]`
(`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex:43`).
RESHER's is `["mix", "resher.approve", :change, "--commit"]`: the commit
with `Approved-By:`, `Approval-Rule:` and `Person:` is that command's
(`resher@2db917e6:tools/gates/approve.ex:515`), and the train writes none of
its own. The command runs in the train's worktree with the entry's recorded
actor as `GATEHOUSE_ACTOR`, unset for a person, not with the `runner` of
the gate steps (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:22`).
A command that exits 0 and adds no commit is a failed approval. A package
names no product: the package reads the list and no more.

The flight has a `phase`: `forming`, `rehearsing`, `proving`, `landing`. The
forming step ends by starting the rehearsal detached, with the file its exit
goes to in the record, and returns; a later pass reads the exit and starts
the proof, holds the train or, when the process is gone and left no exit,
requeues it. The queue takes entries meanwhile, and other repositories form,
land and close. Rejected: one process that rehearses, proves and lands (the
stopgap's first form): the former then serves one repository at a time.

### D6. `prepush_runs_per_landed_lane`

Every prepush a flight starts appends a `train_proof` row to the land log
(train name, kind, run id, started, exit). `Land.figure(:prepush_runs_per_landed_lane, window)`
is the count of `train_proof` rows started in the window over the entries
landed by those trains in the window; `nil` with no landed entry. `mix
gatehouse.land status` prints it for 7 days with the express count; the
vitals flow group of `print-the-delivery-vitals-and-alert-on-thresholds`
reads the same function. Lower is better: one proof for many lanes is the
goal, reruns and bisection halves count against it.

### D7. Cleaning after a landing (`coding-loop/FR-862`)

After the `landed` rows, the lander fetches the handback remote and, for
each ref the flight itself pushed (its train branch and its landing
branch, listed in the record, never a lane's), deletes it with
`--force-with-lease=REF:SHA` when `git merge-base --is-ancestor SHA
origin/main` holds for the value just read. It then removes the train's
worktree with `git worktree remove`, without `--force`, which refuses a
changed or untracked file. A ref or worktree that stays is named once in
the land log and changes no outcome. Refs of a red train stay: its log and
its held entries cite them.

### D8. The rehearsal set (`coding-loop/FR-870`)

`land: [rehearsal_set: ARGV]` is a list with `:out` where a file's path
goes; none set means the entries' `--rehearse` changes alone, so a package
names no product. The flight runs it in the train's worktree after the
approval commits, started detached as the rehearsal is, with the base the
gate uses (`GATEHOUSE_BASE`); its exit goes to a file a later pass reads,
in a phase `selecting` before `rehearsing`. The file holds one change per
line and ends with the line `end`, so a killed writer is seen.

Lagrange's command is `mix lagrange.land --rehearsal-set FILE` over a new
`Ops.LoopRehearsal.rejected/2`, the list `verdict/2` builds its error from
(`lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:274`), read by both. It takes `--scope all`, as
the prepush list does (`lagrange@c5bd47342e:ops/lib/gates.ex:981`). `pending/2`
(`lagrange@c5bd47342e:ops/lib/loop_rehearsal.ex:148`) is not that set: it adds every open change
with no record or a stale one, whatever the diff touches.

- Approved changes: their approval commits touch their directories, so the
  step names them by itself; the stopgap, which approves after the
  rehearsal, adds them to its set by hand.
- Archived changes: a `Change:` trailer names a change the same train
  archives, and the step rejects it without a record in its archived
  directory. It stays in the set; leaving it out leaves the train red
  (Evidence). One turn serves every change (`coding-loop/FR-351`), so it
  costs nothing.
- Nothing computed is nothing proved: a non-zero exit, no exit, the time
  limit `land: [rehearsal_set_s:]` (default 7200) or a file without its last
  line holds every entry with step `rehearsal_set` and the last line of the
  command's log. No requeue: the next train would compute the same.

Rejected: entries name the set. It depends on the merged tree and on the
other entries, which no lane sees when it is queued. Rejected: the train
runs `mix lagrange.loop rehearse --stale`; that is `pending/2`.

## Risks / Trade-offs

- Computing the set compiles the merged train before the prepush does: 22
  minutes on 130 at load 130 when the train raises ash (Evidence). It runs
  outside the forming step and nothing else waits for it.

- A bigger train is likelier red (5 of 7 runs on 2026-11-24 were red, all
  but one at `affected`). The cap of three lanes bounds a split to at most
  five proofs, and the split lands the innocent lanes without a person.
- A settle window adds up to 300 s before a train forms; against prepush
  runs of 25 to 98 minutes it is small, and the maximum wait bounds it.
- The hand-flight probe depends on the host's run list. Where it cannot
  be read, the flight is not taken and `status` says `hand trains: unknown`
  instead of assuming none.

## Open Questions

- Answered by SCR-002: D2 caps a train at `land: [max_lanes:]`, default 3.
- D5 runs `mix resher.approve` unattended inside a train. Nobody has used
  the stopgap's `--approve` on a RESHER entry; the owner confirms that the
  standing permission for Lagrange approvals covers RESHER before a RESHER
  entry names one. Recommended: yes for changes outside RESHER's escalation
  list, as its command already separates them.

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
- The two-repository bridge, read 2026-11-25 as installed at 21:39Z. It is
  in no git repository, so `bridge@HASH` names the first 12 digits of the
  file's sha256 (`sha256sum /home/dev2/orch/trainq.sh`, 243 lines, and
  `/home/dev2/orch/lgtrain.sh`, 127 lines).
  - Queue roots per repository: `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:24`.
  - The hand-train probe by repository: `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:37`.
  - The rehearsal in the background, its exit in a file:
    `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:89`; a later pass collects
    it: `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:128`.
  - Every pass and child with the lock fd closed:
    `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:241`.
  - A refused push held before any landed branch:
    `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:145`.
  - Merged refs and the clean worktree: `bridge@56883c2dd858:/home/dev2/orch/trainq.sh:108`.
  - The RESHER train: approvals `bridge@e5d2ff6b1816:/home/dev2/orch/lgtrain.sh:28`,
    gate `bridge@e5d2ff6b1816:/home/dev2/orch/lgtrain.sh:59`, main push
    `bridge@e5d2ff6b1816:/home/dev2/orch/lgtrain.sh:66` and its refusal
    `bridge@e5d2ff6b1816:/home/dev2/orch/lgtrain.sh:69`; the Lagrange train's
    push and refusal `bridge@e5d2ff6b1816:/home/dev2/orch/lgtrain.sh:120` and
    `bridge@e5d2ff6b1816:/home/dev2/orch/lgtrain.sh:123`.
- MEASURED 2026-11-24 (`/home/dev2/orch/rstrain-1125.md`, sections 2 to 4,
  and `/home/dev2/orch/trainq/events.log`): RESHER's first train by the
  bridge, `rstrain2-1124`, formed at 20:50:01Z while Lagrange's train23 was
  gated, and landed at 21:28:21Z as main `2db917e6`, a fast-forward of
  `0586ceda`; its two refs and those of `rstrain1-1124` stayed on the
  remote. Lagrange's train24 rehearsed from 21:05:08Z to 21:12:20Z inside the
  forming step; a RESHER entry queued then would have waited.
- MEASURED 2026-11-25 00:34 local: with train24 in flight, its wrapper pid
  631263 held fd 9 on `daemon.flock` (`/proc/631263/fd`), though the train
  itself, pid 631264, was started with the fd closed.
- MEASURED 2026-11-25 in a sandbox of two bare repositories with stubbed
  ssh, sudo and mix: the bridge before the change fails 24 of 35 checks (a
  refused push logged as landed, a rehearsal that holds the pass past 8 s,
  refs left behind, a second former refused while a train flies), the
  installed one none.
- RESHER at main `2db917e6`: `resher@2db917e6:.gatehouse.exs:29` (its loop
  settings, no `land:` key in the file), `resher@2db917e6:mix.exs:149` (its
  pin, `6c7f0bad2`, which has the FR-155 lander and not this change),
  `resher@2db917e6:config/readonly_paths.txt:20` (the file is a person's).
- Train 24, MEASURED 2026-11-25 from `/home/dev2/orch/prepush-train24-1124.log`:
  red at `loop.rehearsal` after 3.9 s (line 1580), naming changes without a
  record for lib tree 0a04f4b0; its entry's hand-written list had 14 names,
  and `/home/dev1/lanes/t24fix-1125.md` counts 28 the step judges on
  land/train24-1124 (the other 14 were edited or named by lane/mega-1124,
  approved by the train after its rehearsal, or approved by
  land/approve-lg-1125).
- Train 23 went red earlier, at `openspec.check` (`citations`,
  `/home/dev2/orch/train23-1124.out`), and never reached the step. Its five
  entries had an empty list, and `/home/dev1/lanes/t23fix-1125.md` ran the
  step on their trial merge: 5 changes at scope touched, 6 at scope `all`,
  because land/train14-1124 edits
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. Requeued as train 26
  with a list set by hand.
- MEASURED 2026-11-25 with the stopgap's own computation
  (`rehset-1125`, `/home/dev2/orch/rehset.exs`, 23:54Z to 00:16Z, load 130) as
  a dry run over those five branches: lib tree 6f5858c4, 7 changes by the
  step and 3 by the approvals, 9 in all. In that worktree, with the records
  of the other 8 written, the step still rejects the archived
  `bind-drawn-pages-to-the-generated-backend`; with its record too it passes.
- The stopgap computes the set in the background and holds the train on a
  failure: `bridge@4c9c4804ac1c:/home/dev2/orch/trainq.sh:94`, `:103` and
  `:122` (283 lines).
- On the base, the lander proves each entry alone:
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:239`
  (`Steps.gate` inside `land/4`), and the watch starts no lander:
  `packages/lagrange_loop/lib/lagrange/loop/watch.ex:83` is the only land
  call of `tick/2`. `./.gatehouse.exs` has no `land:` key yet.
