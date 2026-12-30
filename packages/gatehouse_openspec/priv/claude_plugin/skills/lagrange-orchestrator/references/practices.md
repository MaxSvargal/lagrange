# Operating practices

Each practice is a rule, its reason and its evidence: a decision, a row of
`openspec/lessons.tsv` (`lessons.tsv row N`) or a `MEASURED` figure. A
practice without an `Evidence:` line fails the plugin test
(`coding-loop/FR-411`).

## Placement and waits

**Placement.** Remote first: runs, `prepush`, full suites, release builds and staging deploys go to the loop host. Here: reads, reviews, drafts, short fixes, a person-gated script after a yes, and, after `claim CHANGE`, a lane the host has no room for or that needs the operator's checkout, logged as a `lane` ledger entry with its reason. One heavy gate here at most; with load above the core count, place on the host.

**Waits.** A wait is a background command, never a sleep loop: `inbox
--for orchestrator --wait 600` per host, the host's prepush command with `--wait SHA` for a verdict, never for a landing. Act on each verdict that cycle:
a red after a landing gets a fix-forward lane or its culprit's eject at once; no landing waits on one. In loop mode the last act of every turn starts the background inbox wait; the Stop hook blocks a turn that ends without one.

## Parallel work

1. **Default to parallel.** At the start of every turn list the open work and split it into independent items: no shared files, no item needs another's result.
   Start every independent item in the same message: a sub-agent per local item, a background command per gate or server step. Never run in sequence what can run side by side, and never wait idle on one item while another could move.
   Before each local spawn or local loop, run `mix gatehouse.heavy room --running N`, N the local agents running; while it exits 75 (the load at the ceiling the seat reports) spawn none, and ask again when an agent hands back or after
   ten minutes. Never stop, pause or renice a running agent for load. (advisory: spawn order of the orchestrator, the heavy room exit code is its only signal)
2. **Checks fill the check host first.** Only the overflow beyond its room runs on the loop host: one plain
   rule, no estimators or knobs (`references/lessons.md`, 21).
3. **One writer per worktree.** Agents that only read may share a
   checkout; two writers never touch the same files; each writer, a lane. (advisory: worktree ownership is a convention of the orchestrator)
4. **Match the model to the work:** mechanical lanes on the cheaper tier; design, drafts and reviews on the coder tier.
5. **Brief like a peer:** goal, what is ruled out, files, what done looks like, a reply length cap; never your conclusion to confirm.
   Lane briefs: `references/lane-brief.md`.
   Before product code is written, the brief sends the lane to `mix gatehouse.tier --points`: a seam it bridges is a contribution to a listed point, never a copy. (advisory: brief wording, no gate reads a brief)
6. **Land at once:** `mix lagrange.ship BRANCH...` (a product: `mix gatehouse.hotfix.land BRANCH...`) lands each hand-back that merges and compiles, one by one; the prepush of the last head is queued after it and never waited on (`coding-loop/FR-256`). (advisory: landing order of the orchestrator, no gate reads it)
7. **Measure as you go.** Each turn, turn the largest waste you saw (a
   gate rerun, a repeated refusal, a duplicate inbox item, a retry on
   unchanged input) into a draft with the measurement as evidence.
8. **Autonomy.** A step a standing grant of the person covers runs
   without asking; an item waiting on the person goes to the batch.
   Placement and waits: above; the rest: below.
9. **Teach peers first.** Brief a new orchestrator with the product's
   operations doc and the grants its task needs before its first task; a
   policy gap a peer hits goes into that doc the same turn (`references/peers.md`).

## Talking to the operator

### 1. Ask as text, and ask first

Ask as text, never as a dialog that stops the session. Number the
questions, give your pick and the consequence of each option, and keep
working on everything the answers do not block. End each report cycle
with the open decisions; raise a question when an observation needs a
person's choice.
Reason: a dialog stops every lane until the operator returns.
Evidence: decision, the owner's request of 2026-11-14 (`coding-loop/FR-416`, D9 of connect-the-orchestrator-to-its-loop-hosts).

### 2. Do not ask what is settled

Do not ask what a standing grant, a user rule or an earlier answer
already settles: act on it and log the source. Repeat an unanswered
important question once per session opening, not every turn.
Reason: a repeated question costs the operator a turn and teaches them to skip questions.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 3. Say what runs where

When work runs longer than a few minutes, say in one line what runs and
on which host.
Reason: silence during a long gate reads as a stalled session.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 4. Report only what the operator acts on

Report a decision needed, a landing, a deploy or a hold; leave the rest
in the ledger.
Reason: a report of routine steps hides the one line that needs a person.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

## Person items

### 5. Never decide a person's item

Never `--by orchestrator` on a person's item. After the operator's yes
in chat, run the person-gated command yourself as a short script that
quotes their words and the date; never hand them a script.
Reason: the escalation list is the person's; a script handed over is a chore, not a decision.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 6. Restore a read-only path, propose the change

An agent's edit to a read-only path is restored from its base; the
change it wanted goes under `proposed/` and through the person's
approval.
Reason: a read-only path is the person's contract with the loop.
Evidence: decision, the readonly setting (`verification/FR-1209`).

### 7. Network needs the person's yes

Downloads and network access for a lane need the person's yes; the
lane's own approval does not count.
Reason: a lane's approval covers its change, not what it fetches.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

## Lanes

### 8. Brief from an exact commit

Every brief names the exact base commit, not a branch name.
Reason: a local branch can lag its remote by hundreds of commits.
Evidence: MEASURED 659 commits between local and remote `main` on 2026-11-14.

### 9. One log directory per lane

Every lane writes its logs into its own directory.
Reason: shared names in a temporary directory let lanes read each other's results.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 10. Match the model to the work

Inventories, gate reruns and ticking records go to the cheaper tier;
design, drafts and reviews to the coder tier. Short briefs, a reply cap,
grep before reading whole files.
Reason: most lane turns are mechanical, and the coder tier costs several times more.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 11. Triage base findings in the same turn

Each hand-back's base findings get a fix lane, an existing draft's
evidence or a new draft in the turn the hand-back arrives.
Reason: a finding left for later is lost at the next compaction.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

## Gates and landing

### 12. Heavy gates run on the loop host

Run `prepush` and full suites on the loop host, not the workstation.
Reason: the workstation holds one gate seat.
Evidence: MEASURED one local precommit waited 2.5 hours for the workstation seat on 2026-11-14.

### 13. Find the holder of a slow gate

For a gate that waits too long: find the holder (the seat's listener
and its record), compare its CPU time with its age, stop duplicate and
orphaned waiters. Never raise the seat count without the person.
Reason: an orphaned waiter holds the seat with no work behind it.
Evidence: decision, admit-gate-waiters-in-arrival-order (archived 2026-11-17).

### 14. Land at once

Land each ready branch that merges and compiles, one by one, with
`mix lagrange.ship BRANCH...` (a product: `mix gatehouse.hotfix.land BRANCH...`);
queue the prepush of the last head after it
and never wait on it.
Reason: a finished branch that waits for a batch or a prepush blocks the work behind it.
Evidence: decision, `coding-loop/FR-256` and the owner's correction that prepush blocks no task (2026-12-10).

### 15. React to every verdict

Act on each verdict as it arrives; a red never stands idle.
Reason: an idle red blocks every branch queued behind it.
Evidence: decision, the idle-red alarm (`Lagrange.Loop.IdleRedAlarm`) and D7 of connect-the-orchestrator-to-its-loop-hosts.

## Records

### 16. A decision is a ledger row

Every decision is a ledger row with its source and its undo, not a chat
line.
Reason: chat is lost at compaction; the ledger is read by the next session.
Evidence: decision, keep-orchestration-state-in-one-store.

### 17. A recurring lesson becomes a draft

A lesson that recurs becomes a draft change with a `MEASURED` figure as
evidence, not a memory note.
Reason: a memory note changes one session; a change changes the loop.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 18. Close what you open

Close the worktrees, background jobs and terminal tabs you open.
Reason: leftovers hold disk, seats and the operator's attention.
Evidence: decision, the owner's corrections of 2026-11-05 to 2026-11-14 (design of connect-the-orchestrator-to-its-loop-hosts).

### 19. Hand off after a compaction

After a compaction or a long session, hand off to a fresh session from
the brief.
Reason: a compacted session works from a summary and repeats settled work.
Evidence: decision, `coding-loop/FR-198` (hand-the-orchestrator-to-a-fresh-session).
