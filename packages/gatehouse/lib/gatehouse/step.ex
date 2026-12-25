defmodule Gatehouse.Step do
  @moduledoc """
  One gate step: what it checks, how to run it, its prerequisites, the steps
  it starts after (`nil`: the one listed before), its diff scope (`paths:`
  globs, a `scope:` the project's planner decides, or its own `plan:` from the
  changed paths to `:skip`, `{:run, argv}` or `{:warn, text}`: `gates/FR-006`),
  its fix, what it guards (`:isolation` or `:security`, kept off a demotion
  report), the `Gatehouse.Check` whose findings `mix gatehouse.step` reports one
  by one, `actor` when its verdict depends on `GATEHOUSE_ACTOR`
  (`testing/FR-1343`), and `inputs`, naming what it inspects outside the
  checkout, so a ledger row counts only while that stays the same (`nil`: it
  cannot tell, and nothing is reused).

  `tier: :cheap` puts it in the cheap tier: every other step of the run needs
  every cheap step, so a cheap red skips the rest (`testing/FR-1292`).

  A fix is `{:run, command}`, run by `mix gatehouse.fix`; `{:command,
  command}`, one a person decides to run; `{:edit, text}`, where to edit and
  what to put there; or `{:person, command}`, which makes the red a person's
  (`gates/FR-035`).

  `slot` names a budget kind: the step holds a lane slot and a machine seat
  while it runs (`testing/FR-1115`). `suites` marks a step that runs test
  suites: in a push gate it needs only the steps whose output it reads.
  `budget_s` is the seconds before the gate prints a `budget:` warning
  (`gates/FR-027`).

  `whole:` is why a step of `Ops.Gates.list(:openspec_check)` reads the whole tree (`gates/FR-085`).

  `reads:` (`[content: globs, paths: globs]`, for a step with a `scope:`) and
  `tree:` (why the key is the whole tree) only narrow the input key, never the
  plan or the arguments (`gates/FR-030`). `npm` lists the package directories
  whose `node_modules` the step runs (`testing/FR-1236`). `load` is `:steady`
  or `:sensitive`; `load/1` answers for a step that declares none
  (`testing/FR-1378`).

  `tools` names the executables the step's command runs, looked up on `PATH`
  before the gate's first step (`testing/FR-1106`); `needs` names steps.

  `warns` is `[change: "id", until: ~D[...]]`, the change and date that end
  the step's warning, or `:report` for a step whose requirement makes its
  warning a standing report; `Gatehouse.Warns` judges it (`verification/FR-1176`).
  """
  @moduledoc tier: :public
  @enforce_keys [:name, :run, :fix]
  defstruct [
    :name,
    :run,
    :fix,
    :command,
    :whole,
    :check,
    :inputs,
    args: [],
    checks: "",
    needs: [],
    after: nil,
    slot: nil,
    suites: false,
    scope: nil,
    paths: nil,
    reads: nil,
    tree: nil,
    plan: nil,
    guards: nil,
    budget_s: nil,
    actor: false,
    npm: [],
    tools: [],
    tier: nil,
    load: nil,
    warns: nil
  ]

  @type fix ::
          {:run, String.t()}
          | {:command, String.t()}
          | {:edit, String.t()}
          | {:person, String.t()}
          | nil
  @type t :: %__MODULE__{
          name: String.t(),
          run: ([String.t()] -> term()),
          fix: fix(),
          args: [String.t()],
          command: String.t() | nil,
          check: module() | nil,
          inputs: (-> String.t() | nil) | nil,
          checks: String.t(),
          needs: [String.t()],
          after: [String.t()] | nil,
          slot: String.t() | nil,
          suites: boolean(),
          scope: String.t() | nil,
          paths: [String.t()] | nil,
          reads: [content: [String.t()], paths: [String.t()]] | nil,
          tree: String.t() | nil,
          whole: String.t() | nil,
          plan: ([Path.t()] -> :skip | {:run, [String.t()]} | {:warn, String.t()}) | nil,
          guards: :isolation | :security | nil,
          budget_s: number() | nil,
          actor: boolean(),
          npm: [String.t()],
          tools: [String.t()],
          tier: :cheap | nil,
          load: :sensitive | :steady | nil,
          warns: [change: String.t(), until: Date.t()] | :report | nil
        }

  @doc """
  Whether load can fail `step`: its declared `load`, else `:steady` for a
  step that runs a `Gatehouse.Check`, else `:sensitive`.
  """
  @spec load(t()) :: :sensitive | :steady
  def load(%__MODULE__{load: load}) when load in [:sensitive, :steady], do: load
  def load(%__MODULE__{check: check}) when check != nil, do: :steady
  def load(%__MODULE__{}), do: :sensitive
end
