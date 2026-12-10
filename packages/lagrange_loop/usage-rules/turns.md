# Turn kinds

Every model turn of the loop is one declaration (`coding-loop/FR-2179`): a
module that implements `Lagrange.Loop.Turn` and names its `entry/2` (a role,
a tier, `:session` or `:runner`), `tools/1`, `prompt/2`, `schema/0`,
`check/2` and `next/2`. `Lagrange.Loop.Turn.run/4` launches it under the walls
every kind keeps: the context budget, the session spend, the idle rounds, the
soft share, the account slot and the launch window. Each `turn` event names
the kind as `kind`.

- `use Lagrange.Loop.Turn` gives a coder-like kind: the coder's system prompt,
  settings, tools, scout and closing-note schema, no findings and `:tick` on
  every outcome. Override what differs.
- The platform's kinds live under `lib/lagrange/loop/turn/` and are listed in
  `Lagrange.Loop.Turn.Registry`. Add a product kind under
  `loop: [turn_kinds: [MyApp.Turn.Probe]]`; never edit `runner.ex` for it
  (advisory: `runner_names_no_kind_test.exs` catches a kind named in the runner)
- A kind's `next(:pass, ctx)` returning `{:turn, NAME}` starts that kind's turn
  in a fresh session before the task ticks, at most three times a task.
- Config load refuses a `turn_kinds:` module that does not implement the
  behaviour, and a `next/2` naming a kind the registry lacks.
- `runner.ex` names no kind in a branch, a comparison or a function head
  (`coding-loop/FR-2180`); `runner_names_no_kind_test.exs` fails naming the
  line.
- `loop: [ladder:]` maps a tier to `{AFTER, NEXT}` over
  `Lagrange.Loop.Turn.Ladder.defaults/0`: `gate: {1, :standard}`,
  `mechanical: {2, :standard}`, `standard: {2, :deep}` and
  `deep: {:repairs, :restart}` (`coding-loop/FR-2181`). The failed checks are
  counted per task and tier from the event log. Config load refuses a rung on
  a tier `tiers:` lacks and a ladder with a cycle.
- `test/fixtures/turn_requests/` holds each kind's recorded request. A change
  that means to alter one records again with `LAGRANGE_RECORD_TURN_REQUESTS=1`.

## Subjects

A kind that declares `subjects(task, ctx)` (`coding-loop/FR-2182`) lists what
its turn answers one by one. Each subject is a map with `id`, `class`, `text`,
`answers` (the answers its class allows), `blocking`, `evidence` (answers that
need a `path:line`) and `reason` (answers that need a reason). A class is the
set of those lists shared by its subjects, for example `access` with `met`,
`missing` and `n/a`, where `missing` blocks, `met` needs evidence and `n/a`
needs a reason.

- `Turn.run/4` lists the subjects in the prompt and adds an `answers` array
  (`subject`, `answer`, `evidence`, `reason`) to the kind's schema; a new
  subject class adds no schema field of its own.
- `Lagrange.Loop.Turn.Subjects.check/3` runs before the kind's `check/2` and
  returns one blocking finding per subject left unanswered, answered twice,
  answered outside its set, answered with a blocking answer, with a `path:line`
  the worktree lacks, or with an empty reason. A `pass` with a finding becomes
  `block`.
- An answer naming no listed subject is recorded as an `extra_answer` event and
  otherwise ignored. The `turn` event holds the subjects and the answers.
