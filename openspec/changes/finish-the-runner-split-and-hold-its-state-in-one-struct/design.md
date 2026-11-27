## Context

Extends the approved `split-the-runner-by-responsibility` (status
approved, 0 of 4 tasks done on 2026-11-24), which is not edited. That
change runs first; this one places what it leaves in `Runner` and gives
the modules it creates one state type.

## Evidence (MEASURED 2026-11-24)

Read on `main` at `526adf831` with `wc -l`, `grep` and `git log`.

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: 3533 lines; 137
  commits from 2026-10-25 to 2026-11-24; 66 open changes cite
  `runner.ex`.
- By the split's plan (proposal of `split-the-runner-by-responsibility`):

| Section | Lines | Target |
|---|---|---|
| driver, start, pick, finish, review, archive, land, rehearse, push (`:80` to `:1041`, less the slot) | about 875 | `Runner` |
| slot of a loop (`:258` to `:342`) and of an answer (`:3170` to `:3222`) | about 140 | not placed; here `Runner.Slot` |
| base (`:1042` to `:1168`) | about 125 | `Runner.Base` |
| unmoved red, person reds, switch, the check and its reuse (`:1237` to `:1565`) | about 330 | not placed; here `Runner.Check` |
| start of a task, session, attempt, turn, record (`:1169` to `:1236`, `:1566` to `:2043`) | about 545 | `Runner.Turn` |
| judge, overflow, stop, blocked, stable (`:2044` to `:2224`, `:2402` to `:2682`) | about 460 | `Runner.Outcome` |
| park, keep, close, refusal, subtasks, record, figures, trace (`:2225` to `:2401`, `:2683` to `:2895`) | about 390 | `Runner.Transition` |
| answer and its delivery (`:2896` to `:3533`, less the answer's slot) | about 585 | `Runner.Answer` |

- The state map: 34 keys built at `:353`, 21 at `:2936` (one, `restored`,
  only there), 7 added later (`ahead`, `landed`, `base_conflicts`,
  `started`, `refused`, `subject`, `conflict`); 23 `Map.get(st, ...)`, 5
  `st[:...]`; 4 two-key maps passed as the state (`:223`, `:309`,
  `:329`, `:3209`). Each `Map.get` key has one default across its uses,
  so a struct default can equal it.

## Decisions

### D1. The interface

```elixir
defmodule Lagrange.Loop.Runner.State do
  @enforce_keys [:loop, :root]
  defstruct [
    # set by both builders
    :loop, :root, :run, :worktree, :base, :brings, :config, :coder,
    :profile, :check, :agent, :change, :session, :last_check, :last_note,
    :soft, agent_opts: [], branches: %{}, waits: [], radius: %{},
    # set by the loop builder
    :mode, :fingerprint, :prior, :progress, :refetch, :land_steps,
    depends: %{}, held: MapSet.new(), streams: %{}, notes: [],
    stalled: %{}, land: true, preformat: [], review: [],
    # set by the answer builder
    :restored,
    # set on the way
    :ahead, :refused, :subject, :conflict, landed: [], started: 0,
    base_conflicts: MapSet.new()
  ]

  @type t :: %__MODULE__{}
  @spec loop(Path.t(), tuple(), tuple(), keyword(), {struct(), Path.t()}) :: t()  # go/5's map
  @spec answer(Path.t(), struct(), map(), keyword()) :: t()                       # answer/4's map
  @spec event(struct(), Path.t()) :: t()                                          # %{loop:, root:}
end

defmodule Lagrange.Loop.Runner.Slot do
  @spec place(Path.t(), struct(), [String.t()], map(), keyword(), keyword()) ::
          {struct(), Path.t()} | {:slot_timeout, map()}
  @spec timeout(Path.t(), struct(), map(), pos_integer()) :: {:ok, :stalled, struct()}
  @spec take(Path.t(), tuple(), tuple(), keyword()) :: {:ok, map(), struct()} | {:error, String.t()}
end

defmodule Lagrange.Loop.Runner.Check do
  @spec start(State.t(), map()) :: {State.t(), map()}
  @spec run(State.t(), map()) :: map()
end
```

A default in the struct is the default the one `Map.get` of that key
reads today; a key no `Map.get` reads defaults to `nil`, as a missing
map key reads through `Map.get/2`. `landed` defaults to `[]` because
`Map.update(st, :landed, [change], ...)` starts it at `[change]`, which
`[change | []]` equals.

### D2. Order

1. `split-the-runner-by-responsibility` (approved) moves its five
   modules.
2. This change moves `Slot` and `Check` (task 1.2), then the state
   (tasks 1.3 and 1.4).

## Risks

- A key a test builds into a state map by hand: `git grep -n
  'Runner\.' packages/lagrange_loop/test` showed no test that builds the
  runner's state; every test goes through `run`, `answer` or the mix
  task. Task 1.3 checks it again.
