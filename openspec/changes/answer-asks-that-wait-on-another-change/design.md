## Context

`let-the-steward-answer-the-common-asks` (open, lane `lane/lgautonomy-1128` tip 97a586703) defines a rule as a policy entry `limits: [rule: NAME]` decided by `Lagrange.Loop.Steward.AskRules.decide/4` from the ask row, the later stream rows and the steward's checkout at main, with caps `per_run` (default 2) and `answers_per_day` (default 60), a shadow trial before live (promotion), and answer texts ending `(steward rule NAME)`. This change adds one rule in those terms and does not touch the others. It lands after that change; `depends_on` stays empty because that change is not on main yet, and the gate's task ledger orders the two.

## Goals / Non-Goals

Goals: hold a run that waits on another change and resume it on the landing, with no person. Non-goals: see the proposal.

## Decisions

### D1. The trigger is the ask's own words

The rule matches an ask of the form "blocked: ... CHANGE ..." naming a change directory that exists under `openspec/changes` on main, or in the archive, and that is not the asking run's own change. A change name that is not found skips silently (a shadow `skip` row), never guessing.

### D2. Hold answer

If CHANGE is open on main (not archived, no `landed` event): answer "hold: CHANGE has not landed; make no edit and end the turn; the steward will resume this run when it lands (steward rule waits_on_change)". The state row `waits.RUN` holds `change`, `ask_id` and the hold time.

### D3. Resume on the landing

Each live pass, for every `waits.RUN` row, tests the landing: CHANGE is archived on main, or a `landed` event of the run store names it. On landing it sends "CHANGE landed: merge main and go on with the task (steward rule waits_on_change)" to the same run through the host's `answer/3` (the path of `coding-loop/FR-1656`), writes the audit row and deletes the state row. A run that is withdrawn or closed meanwhile drops its row with a `dropped` audit row.

### D4. Caps

The hold and the resume each count against the entry's `per_run` and the day's `answers_per_day` of the rule family. A row older than `hold_days` (policy limit, default 7) escalates once as `stale_hold` and is kept until the person acts. The entry goes live through the same shadow trial (`coding-loop/FR-1655`).

### D5. Audit

The steward digest lines are `hold RUN waits CHANGE`, `resume RUN CHANGE landed` and `stale RUN CHANGE`, each with the ask id, as the other rules' answers are listed.

## Risks / Trade-offs

- A change named in the ask text may not be the real blocker; the answer is bounded by `per_run` and the hold only costs the run's wait, which the ask already stated.
- A change that never lands holds the run for `hold_days`, then a person is told.

## Evidence

1. Owner brief 2026-11-28 (translated): analyse the loop agents' work, fix all errors, resolve all problems, automate the processes.
2. Open change `let-the-steward-answer-the-common-asks`, lane `lane/lgautonomy-1128` at 97a586703: its design lists the rules `base_conflict`, `waits_on_task`, `harness_fixed`, `overflow` and `no_answer`; `waits_on_task` reads "an earlier task E of the same change"; no rule reads another change. Its Evidence 4 names the hand-classified answer files `~/lanes/lginbox2-1128-answers.tsv` and `~/lanes/rsinbox2-1128-answers.tsv`, whose rows include "waits on unlanded work".
3. `packages/lagrange_loop/lib/lagrange/loop/train.ex:35` and `packages/lagrange_loop/lib/lagrange/loop/staging.ex:243`: a landing is recorded as the event kind `landed`.
4. `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:469`: runs and their asks are events of the run store; a parked run takes an answer through the inbox.
5. No open draft covers it (grep of `openspec/changes` for `waits_on_change` and `mix gatehouse.openspec.roadmap --json`, 2026-11-29, lagrange@d5847eede); `raise-a-plan-item-when-the-event-it-waits-for-happens` raises plan entries, not parked runs.
