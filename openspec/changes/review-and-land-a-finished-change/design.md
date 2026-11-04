## Context

`run-a-change-through-a-coding-loop` leaves a converged change on its
branch. Since 2026-11-05 no person reads the code
(`keep-people-on-the-specs-and-agents-on-the-code`): another agent judges
the change against what was approved, and the runner archives it and
moves the base. Later drafts land other branches the same way: a plan and
a steward's draft (`start-a-loop-when-a-change-is-approved`) and a revert
(`revert-a-red-base-and-stop-on-cost`).

## Decisions

- **A change the loop runs is never `in-progress` on the base.** Ticks and
  commits land on the run's branch; the base sees the change go from
  approved to archived in one fast-forward. What is running now is the
  loop's `status`, not a field a person or agent edits.
- **The reviewer is another session, not another pass of the coder.** It
  gets the specification and the diff, never the coder's reasoning, so it
  judges what was built against what was approved. For `critical` it runs
  on another model: two sessions of one model share blind spots.
- **The finish is the runner's, through the same gate.** Archive and lock
  are one commit; the rebase is graded again before the base moves, so a
  base that moved under the run never turns red. Push stays off unless the
  product turns it on, because publishing is outward-facing.
- **Archive is a runner step, not the reviewer's or a skill's.** Archiving
  is mechanical: `openspec archive` and the lock either pass or refuse. The
  reviewer stays read-only so it can only judge, and a skill would spend a
  session on a command. An agent is called only when the command refuses,
  as a repair run holding its error.
- **One merge lock per repository.** Streams run at once, but finishes
  reach the base one at a time, each rebased on the last one's result and
  graded again, so two green branches never make a red base. A conflict
  gets one repair run before it parks: most conflicts in generated files
  and lock files are mechanical.
- **The runner cleans up what it made.** It removes the worktree and branch
  when the base moves, and `gc` finds what a crash left. It reads its own
  run table, not branch names, so a person's branch is never removed.
- **Landing is one requirement, the finish one caller.** Rebase, finish
  gate, fast-forward and the recorded head are `coding-loop/FR-032`, so a
  plan, a steward's draft and a revert land as a finish does without a
  copy of the steps.
- **A recorded head is a green base.** The finish gate passed on that tree
  when it landed, so the check before the first turn
  (`coding-loop/FR-021`) reads the record instead of grading the head
  again; a head nobody recorded is graded in a scratch worktree.
- **A critical change needs mutants.** Without a mutation command in
  `finish: [critical:]` the last oracle of a change no person reads is
  missing, so the start refuses before a turn is paid.

## Reuse record

- `Gates.tree_hash/1`, the `prepush` ledger and `Gatehouse.HeavyRun`.
- `openspec archive` and `mix gatehouse.openspec.lock --write`.
- `GATEHOUSE_ACTOR=runner` from `keep-people-on-the-specs-and-agents-on-the-code`.
- The core's repair run and asks for findings, conflicts and refusals.

## Risks / Trade-offs

- **No person reads the code.** The trade is stated in
  `keep-people-on-the-specs-and-agents-on-the-code`; the reviewer on
  another model and the radius's finish commands are its compensation.
- **The merge lock serialises finishes.** A slow finish gate holds the
  next landing; `prepush`'s ledger skips a tree it already passed.

## Enforcement

The reviewer's tools cannot write (`coding-loop/FR-019/S2`). The finish
commit is made with `GATEHOUSE_ACTOR=runner`. The lock is taken before the
rebase (`coding-loop/FR-032/S1`). `gc` reads the run table, not branch
names (`coding-loop/FR-026/S3`).

## Overlaps

Where a change already on `main` builds the same part, that change owns
it.

- `review-each-diff` (`verification/FR-906`) builds one report per diff
  (blast radius, surviving mutants, affected tests, scope) and the
  plug-in for an outside model judge; that change owns the report and
  the judge, so the reviewer's prompt holds that report beside the diff,
  and this change owns only the blocking verdict and the repair rounds.

## Open Questions

None.
