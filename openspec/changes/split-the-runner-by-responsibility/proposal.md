## Why

`packages/lagrange_loop/lib/lagrange/loop/runner.ex` is about 2000
lines. In one module it drives a loop, runs one coder turn, classifies
the turn's outcome, applies the run's transition, delivers an answer and
follows the base. Every loop change touches it, so lanes on different
concerns collide in one file, and a reader has to hold all of it to see
one path. `split-an-overflow-once-without-estimates` deletes the
estimate ladder first, so less is left to move.

## What Changes

- `Lagrange.Loop.Runner` keeps the loop driver: `run/…` and `exit_code/1`,
  loop start and refusal, task picking, finish, review, archive, land,
  rehearse and push. `answer/4`, `record/…` and `trace/…` stay public on
  it as one-line delegates, so every caller and test is unchanged.
- `Lagrange.Loop.Runner.Turn` holds one coder turn and its repair ladder:
  starting a task, the session, the attempt, the turn, the limit notice,
  the turn's record, and repair and restart.
- `Lagrange.Loop.Runner.Outcome` classifies a finished turn: the judge,
  the note, overflow, stop, blocked and the stable part. It returns a
  value and calls no store action.
- `Lagrange.Loop.Runner.Transition` applies the result: park, keep,
  close, stall, the kept ref, subtasks, and the run events (`record`,
  progress, envelope, figures, trace).
- `Lagrange.Loop.Runner.Answer` holds `answer/4` and its delivery.
- `Lagrange.Loop.Runner.Base` holds park-on-base, bring-base and the base
  conflict.
- The calls run one way: Runner -> Turn -> Outcome; Turn, Answer and
  Base -> Transition. `st` stays the map it is today.

## Non-Goals

- No behaviour change, no renamed event, no new option. Not a line of a
  test changes.
- No state struct, behaviour or protocol over `st`.
- No change to any other module of `lagrange_loop`.
- Moving the runner onto `lagrange_engine`, which already has leases,
  stage clocks and Oban. That move is far off, so the split stays: the
  later changes of this sequence need its modules now.

## Impact

- `lagrange_loop`: `runner.ex` and five new files under
  `lib/lagrange/loop/runner/`. No test file changes.
- Later changes edit different files: `queue-answers-for-the-supervised-loop`
  edits `Answer` and `Transition`, and `pin-each-loops-inputs-at-its-start`
  edits `Base` and `Turn`.
