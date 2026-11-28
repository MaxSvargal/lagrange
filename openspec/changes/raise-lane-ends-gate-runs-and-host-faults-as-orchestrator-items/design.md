## Context

The orchestrator's cycle is "wait for work, classify, decide" (orchestrator skill, "The cycle"). In loop mode it waits on the inbox; in practice on 2026-11-26 to 2026-11-28 it waited on session scripts, because three of the event kinds it acts on never reach the inbox: a lane's end, a check-host gate run's end, and a host fault. The platform queue already raises a returned entry (`packages/lagrange_loop/lib/lagrange/loop/train.ex:121`), so this change adds the other three and a blocking read.

## Decisions

- **D1. The inbox stays the one queue.** No second event bus: each event kind opens an `Item` through `Lagrange.Loop.Inbox.open/2` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:20`) with a key, so a repeated tick opens nothing new. The journal of `keep-one-journal-and-one-cause-vocabulary` can import the same rows later.
- **D2. The cursor is per addressee and client, in the store.** A row `{addressee, client, seen_at, seen_ids}`. A new session passes the same client name (default the host account) and reads from the old cursor; `--from-start` reads every open item. Nothing lives under a session directory.
- **D3. Wait by store notification, polling as a fallback.** The wait subscribes to the store's item writes when the watch serves it, and reads every 15 s otherwise. Both return at the first item past the cursor.
- **D4. A lane is read from its record, not from a process list.** The record of `coding-loop/FR-831` (approved `start-a-lane-agent-on-a-host-from-a-brief`) names the log and report paths and the pid. The done marker is the last line matching `^[A-Z0-9]+-(DONE|FAILED)\b` of the report, as the lane rules write it. A lane started before that change has no record and is not read (the waiter scripts read file names; the record is the durable form).
- **D5. Host faults are read through the fleet file.** For each host of the fleet file, `systemctl --failed` and `systemctl --user --failed` for each account the host profile names. Units the profile lists under `ignore_units:` are skipped (healthcheck.sh skipped `docker.service`, `docker.socket`, and the xdg-desktop and xfce4 user units). A host that does not answer opens `host_unreachable`, never a unit item.
- **D6. Check-host run ends.** The lane-gate entry prints `lane-gate: run ID of REPO, gate G, tree T, exit N` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:64`); `status ID` prints the state. The watch reads `status ID` for each run id a lane record or the orchestrator ledger names and opens `gate:ID` when it has ended.

## Evidence

- Waiters in the input: wait1124.sh to wait1124k.sh (11 scripts, each with a fixed list of lane and train names and a 300 s sleep), wait3.sh, wait4.sh, waitlanes.sh (180 s), waitbriefs.sh (30 s, 340 rounds); healthcheck.sh writes its seen file under a session scratchpad path.
- decisions-tail.tsv: 42 lines on a `-DONE`/`-FAILED` marker, 34 on `LANDED`, 20 on a red or held train, 4 on an alert. Examples: `2026-11-28T03:50:11Z rsconf-requeue` (RSCONF-DONE), `2026-11-27T19:55Z seat1-orphan` (a seat holder that outlived its run, found by hand 7 h later).
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:380`: `["inbox"]` takes no option.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1393`: the watch already names a loop unit that failed several times; it does not look at other units.

## Covered elsewhere (read before building)

- Plan items due on an event: approved `raise-a-plan-item-when-the-event-it-waits-for-happens` (`coding-loop/FR-910`, 0 of 3 tasks) and `keep-the-orchestrators-plan-in-the-loop` (`coding-loop/FR-876` to `FR-878`, 0 of 6).
- Holds lifted on an event: approved `lift-a-hold-on-the-event-its-lift-condition-names` (`coding-loop/FR-906`, `FR-907`, 0 of 4).
- A lane's review on its done marker: approved `review-a-lane-hand-back-and-queue-it-by-the-steward` (`coding-loop/FR-908`, 0 of 5).

## Risks / Trade-offs

- [Item noise from flapping units] -> one item per host and unit, closed only when the unit is no longer failed; reopened at most once an hour.
- [ssh per tick] -> the unit read runs every fifth tick and is bounded at 20 s per host.

## Open questions

- Should a `lane_gone` item also start the lane review of `coding-loop/FR-908` (recommended: no, a lane with no marker needs a person or orchestrator look)?
