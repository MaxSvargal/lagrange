## Why

On 2026-11-29 at 11:15 MSK the loop host's inbox held 118 RESHER runs and
98 Lagrange runs waiting on an ask for more than 30 minutes, the oldest
since 2026-11-13. Almost none of them is a product question. They are
process questions the platform already knows how to answer:

- 61 runs ask about a task the base has ticked, or a change or task the
  base no longer holds. `Lagrange.Loop.Inbox.withdraw/2` withdraws only
  the tasks the picker skips (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:343`),
  so a ticked task's ask waits forever. The approved
  `end-and-repair-parked-runs` (`coding-loop/FR-504`, task 1.2) and
  `close-every-ask-its-run-can-no-longer-take` (`coding-loop/FR-737`,
  `coding-loop/FR-738`) describe this and are unbuilt; the lane that
  built FR-504 (`lane/askfix-1125`, commit 380538f46) is 776 commits
  behind main and conflicts in eight loop files.
- 68 runs wait on an earlier task or another change. The runner holds a
  run that waits by itself only when the coder wrote the structured note
  of `coding-loop/FR-779` (`packages/lagrange_loop/lib/lagrange/loop/blocked.ex:71`);
  every older free-text `blocked:` ask waits on a person.
- 26 runs parked on a harness fault or on a base conflict in derived
  files only (`mix.lock`, the gettext catalogue). The machine-park retry
  of `coding-loop/FR-795` reads only runs whose `kind` is a machine kind
  (`packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex:20`), and
  every one of these was parked before `kind` existed.
- 17 runs are refused commits: "nothing is staged"
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:278`)
  or a hook finding, each asking for `subject: TEXT` or a resume
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3002`).
- 21 runs ask about a base conflict in code, and 61 are free-text blocks
  the runner cannot read: 1 that is no block, 1 over budget, and 59 of
  no kind it knows.
  Lagrange's standing setting already merges a moved base
  (`./.gatehouse.exs:183`), but only inside a turn
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1293`); a run that
  parked before keeps its ask.

The steward has rules for some of these
(`packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex:51`), but
it acts only on policy rows a person adds on the host, and it does not
see RESHER. The owner's goal (2026-11-29, translated): the loops run by
themselves and close 100 and then 200 RESHER tasks a day; process
questions never wait for a person.

## What Changes

- **`coding-loop/FR-1927`: the runner settles process asks on each tick.**
  `Lagrange.Loop.Settle.tick/4` runs in the watch's tick after the
  picker's withdraw. It reads each waiting run addressed to the
  orchestrator, with no recorded answer and older than 15 minutes, into a
  class, records the class's answer through `Lagrange.Loop.Decide` as the
  runner (one winner, the watch delivers it), and writes a `settled` event
  and a log line per decision. Product questions, change requests and
  escalated asks are left to their addressee.
- **`coding-loop/FR-1928`: a stale ask is withdrawn.** A run of a change
  the base no longer holds, of a task gone from its `tasks.md`, or of a
  task the base ticks is withdrawn. This builds the behaviour of
  `coding-loop/FR-504` and `coding-loop/FR-738` in the tick; their own
  named tests stay with their tasks.
- **`coding-loop/FR-1929`: a moved base is settled by its paths.** A
  conflict in derived files only is retried once on the base, where the
  runner's base rule (`coding-loop/FR-364`) regenerates them; any other
  conflict goes to the coder with a merge answer under
  `standing: [base_moved: :merge]`, and waits under `:ask`.
- **`coding-loop/FR-1930`: refused commits and harness faults are
  settled.** "Nothing is staged" closes a task already committed on its
  branch, commits a kept tree that differs from its parent with a
  `subject:` answer taken from the task line, and resumes an empty turn.
  A hook finding resumes the coder once, then escalates. A harness fault
  is retried once on a fresh seat, then opens one alert naming the
  harness. A run whose `kind` is a machine kind stays with
  `coding-loop/FR-795`. A harness fault addressed to the person is
  addressed to the orchestrator and settled the same way, and an empty
  ask is read as a harness fault and rewritten from the run's log
  (hotfix 2026-12-02: on the RESHER loop on 130, runs of 240 (tasks 2.1,
  2.2) and 08 (11.2) waited with an empty ask nobody could answer, and
  08's 10.8 "chown deps _build" went to the person, so the orchestrator
  could not answer it; last 24 hours there: 23 task runs, 1 converged,
  17 waiting, 91 failed loops).
- **`coding-loop/FR-1931`: a coder's free-text block is read into its
  kind.** A block naming an earlier open task, or another open change,
  becomes the hold of `coding-loop/FR-779` and lifts by itself
  (`packages/lagrange_loop/lib/lagrange/loop/blocked.ex:214`). A block
  that is none resumes the coder with that line
  (`tell-the-coder-what-is-not-a-blocker`); an over-budget block splits;
  a spec gap and a step only a person takes are escalated to the person
  once; any other block asks the coder for its kind once, then escalates.
- **`coding-loop/FR-1932`: stale items close on each tick.** An open
  orchestrator item of a change the base no longer holds, and an
  undecided ask item whose run no longer waits (the tick half of
  `coding-loop/FR-737`), and a notice whose `until` or `resume at` time
  is past, close.
- RESHER's standing setting: the orchestrator's person commit adds
  `standing: [overflow: :split, base_moved: :merge, reserve: [:critical],
  split_depth: 2]` to RESHER's `loop:` (design D6).

This change completes, without editing them: `coding-loop/FR-504` of
`end-and-repair-parked-runs` (the withdraw of closed tasks and gone
changes), the tick half of `coding-loop/FR-737` and `coding-loop/FR-738`
of `close-every-ask-its-run-can-no-longer-take`, and the waits_on_task
and waits_on_change rows of `let-the-steward-answer-the-common-asks`
(`coding-loop/FR-1653`) and `answer-asks-that-wait-on-another-change`
(`coding-loop/FR-1879`), which needed a host policy row; the runner now
does them in every repository with no row. It supersedes nothing.

## Capabilities

### New Capabilities

### Modified Capabilities

- `coding-loop`: the runner settles the process classes of its asks.

## Impact

- Code: `packages/lagrange_loop/lib/lagrange/loop/settle.ex` (new), one
  line in `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, the
  `:settle_hold` action of `Lagrange.Loop.Store.TaskRun` (no migration).
- App: `lagrange_loop`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/settle_test.exs`.
- Cost: one `git show` of a `tasks.md` per waiting run per tick, and one
  `ls-tree` of the base's changes.
- Escape hatch: revert the one line in `watch.ex`; recorded decisions
  stay in the store as any orchestrator answer does.
