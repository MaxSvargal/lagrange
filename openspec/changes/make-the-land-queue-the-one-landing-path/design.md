## Context

Three implementations land branches today (proposal.md, Why). The platform queue is the one to keep: it is a package, it is tested, it has one store per repository under the common git directory, one lander lock with stale recovery, a train former (`Train.pick/2`, `form/3`), a bisection plan (`Split.red/3`) and pure drain logic (`Train.drain/3`) whose proof and landing are functions it is given. What it lacks is what the bridge grew around it: an urgent lane, landing before the full prove, a memory of `main`'s own reds, a culprit search after landing, and the seat order. This change adds exactly those, as settings and data of the one queue, so that the bridge's verbs become calls of it.

## Goals / Non-Goals

Goals: one entry kind, one unit (the batch), one check policy, one record of `main`, one seat order, and a bridge that can only shrink. Every landing path (a loop's finish, an orchestrator's queueing, a hotfix) enqueues on the one queue.

Non-goals: proposal.md, Non-Goals.

## Model

```
enqueue(branch, priority, options) --> Store (queue/, held/, land log)
                                         |
             tick of the lander (one per repository, Lock)
                                         |
                pick: urgent entries first, else FIFO, <= max_lanes
                                         |
                form: merge in order onto main in a throwaway worktree
                 |- conflict --> held(merge) --> FR-1623 merge main / FR-1888 lane
                                         |
                check (land: [check:]) on a seat, class `land`
                 |- green, or red only where the main record is red --> land (CAS of main)
                 `- red of its own --> Split: halves, culprit held --> FR-1888 fix lane
                                         |
       prove: :after --> full prove of the new main, class `main`, newest replaces queued
                                         |
                                   main record
                 |- green --> close main-red item
                 `- red --> main-red item; suspects = batches since last green
                            --> culprit --> fixforward item (no revert)
```

There is one unit, the batch. A train is a batch of normal entries; a hotfix is a batch of urgent entries; a wave is not needed, because a conflict leaves the batch at the door and becomes the entry's own merge (FR-1623) or lane (FR-1888) instead of the lander's merge session.

## Decisions

### D1. Priority is a field of the entry (`coding-loop/FR-1966`)

`"priority" => "urgent" | "normal"` in the entry map; absent reads as `normal`. `Train.pick/2` takes urgent entries only while any is queued and not held, at most `max_lanes`, in queue order; otherwise it picks as today (approvals first, then the oldest). An urgent batch never carries a normal entry, so a red of a normal entry cannot hold a hotfix. `--urgent` needs `--grant ID` from the grants table, the same as the `hotfix` verb of `coding-loop/FR-1621`, and the verb stays as a spelling of `enqueue --urgent`. The settle window does not apply to urgent entries: they are due at once.

### D2. The check policy is two settings (`coding-loop/FR-1967`)

`land: [check: :affected | :full, prove: :before | :after]`, defaults `:full` and `:before`, which is the behaviour of `coding-loop/FR-849` and `FR-850` unchanged. Lagrange and RESHER set `check: :affected, prove: :after`, the owner's affected-only grant of 2026-11-27. `Train.drain/3` takes the check as `:prove` (it already does) and an `:after` function called with each landed batch; the lander's `:after` queues the full prove of the new `main` as a heavy-run ticket of class `main` whose key is the repository, so a newer ticket supersedes a queued older one (`Gatehouse.HeavyRun.Queue` supersedes by descendant sha on one branch already, `deployment/FR-386`). One prove of `main` runs at a time per repository. The next batch does not wait for it.

### D3. The main record (`coding-loop/FR-1968`)

`main.json` beside the queue in the store directory: `{"sha", "state": "green" | "red", "steps", "tests", "log", "since", "green_sha"}`, written only by the prove of `main`. `Split.red/3` receives the record's red steps and tests as the verdict's `"base_red"` and `"base_tests"`. The new plan `{:land, entries}` applies when the policy says `base_red: :land` (Lagrange and RESHER) and every red step of the verdict is in `base_red` and every failing test in `base_tests`; `drain/3` lands such a batch and writes `base_red` into its land-log row. Without the setting a base red keeps `coding-loop/FR-850/S7`: one rerun, then hold all. A host cause (`overload`, `door`, `killed`) is unchanged.

### D4. A red main names its batch (`coding-loop/FR-1969`)

Suspects are the land-log rows after `green_sha`, in order. One batch of one entry: culprit. One batch of several: `Split` over that batch with the failing tests as the check (affected selection of those tests only). Several batches: the failing tests run alone on each landed `main` in order, oldest first, on class `main` seats; the first red names its batch. The item `fixforward:REPO:BRANCH` goes to the inbox (`coding-loop/FR-1617` alert items) with steps, tests and log; the culprit's change gets a fix task through `coding-loop/FR-1888`. Landing goes on throughout: `main` red on a test does not stop batches whose check is green or base red only (D3).

### D5. One seat order (`coding-loop/FR-1970`)

`lagrange-lane-gate REPO GATE --class main|land|lane` (default `lane`). At each claim a free seat goes to the oldest waiting run of the highest class: `main`, then `land` (urgent before normal by the caller's `--urgent`), then `lane`. This replaces `deployment/FR-1685`'s rule that reads the `hotfix/NAME` ref to find a hotfix check.

### D6. The bridge only shrinks (`coding-loop/FR-1971`)

`ops/baselines/bridge_lines.ceiling` holds the line count of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`. A source rule compares the file with the ceiling on every diff that touches either: more lines than the ceiling is red with the file, the count and the ceiling; fewer lines with the ceiling unchanged is red too, asking the same commit to lower it, so the ceiling follows every port. The live copy on dev2 is synced from the tracked one (`deployment/FR-1624`) before the first port, so that the tracked file is the bridge.

## Build order

Each step lands on its own; each port deletes its bash in the same commit and lowers the ceiling (D6).

1. `land-every-branch-through-a-platform-train-queue` tasks 1.1, 1.2, 4.1: the bridge is tracked and runs as a unit, the live copy replaced by the tracked one. Then this change's task 6.1 sets the ceiling.
2. This change, tasks 1 to 3 (FR-1966, FR-1967, FR-1968): the queue's pure logic, testable without a host.
3. `carry-the-train-bridges-verbs-into-the-land-queue` tasks 1.1, 2.1 (FR-962, FR-963): the enqueue options and the import of the bridge's entries; `--priority loop` reads as `--urgent`.
4. `keep-one-train-in-flight` tasks 1.1, 2.2, 3.2, 3.4, 3.6 (flight, holds, train steps, clean worktrees, rehearsal set); task 3.1 (express, FR-851) is carried by FR-1966 and closes with a pointer to it.
5. `land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge` tasks 1.1, 1.2, 2.1, 3.1 (FR-1621 as `enqueue --urgent`, fix-forward items, static red pinning, the bridges table). FR-1647 (keep the flight when a hotfix shares no path) is moot under `prove: :after`, where a hotfix does not void a check in flight: its task closes with a pointer to D2.
6. This change, tasks 4 and 5 (FR-1969, FR-1970).
7. Cutover: `keep-one-train-in-flight` 4.1 and 4.2 for Lagrange, then RESHER; `mix gatehouse.land bridges` prints `retire: yes`; `land-every-branch-through-a-platform-train-queue` 4.3 removes the bridge.

## Register

`register.tsv` lists the 232 open changes whose proposal names landing, checks, queues or seats twice or more, with status, tasks done and open, component and disposition:

- `path`: on the build order above; built as written.
- `folded`: its requirements are carried by a requirement of this change, named in the note; a draft is dropped, an approved one is withdrawn by the person.
- `superseded`: the model removes its need; same handling as `folded`.
- `built`: every task ticked.
- `independent`: about what a check or a seat does inside, not about the landing model; it stays, and it adds no landing behaviour outside the queue.

## Risks / Trade-offs

- **A red main lasts longer under `prove: :after`.** A batch whose check is green can still red the full prove. D3 keeps the next batches landing and D4 names the culprit within one prove round; the owner's grant accepts this for fix-forward speed. The alert is the item of D3.
- **Base-red landing can hide a second failure in the same step.** D3 compares failing tests as well as steps, so a batch that adds a new failing test in a step that is already red is still the tree's red.
- **Two queues during the cutover.** Until step 7 the bridge lands; the platform queue runs only in tests and in the cutover day of `keep-one-train-in-flight` 4.2. The import of FR-963 moves entries once; the bridge then stops taking new ones.

## Open Questions

None. The owner decided the model on 2026-11-30.

## Decisions Log

- 2026-11-30, owner: agreed to one queue, one batch, one check policy, conflicts as ordinary tasks, one main-red signal and one seat order, and asked for it to be designed in depth and built.
- 2026-11-30, orchestrator: a moratorium on new landing drafts; `fold-a-long-landing-queue-into-one-merge-wave` and `gate-a-hotfix-on-its-precommit-and-alert-a-red-main` are not approved and are folded here (register).
