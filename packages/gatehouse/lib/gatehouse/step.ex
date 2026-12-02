defmodule Gatehouse.Step do
  @moduledoc """
  One gate step: what it checks, how to run it, its prerequisites, the steps
  it starts after (`nil`: the step listed before it), its diff scope (the
  `paths:` globs it reads, a `scope:` the project's planner decides, or its
  own `plan:`, from the changed paths to `:skip`, `{:run, argv}` or `{:warn,
  text}`, ahead of any planner: `gates/FR-006`), its fix, what it guards
  (`:isolation` or `:security`, which keeps it off a demotion report), the
  `Gatehouse.Check` behind it, whose findings `mix gatehouse.step` reports
  one by one, `actor`, set when its verdict depends on `GATEHOUSE_ACTOR`
  (`Gatehouse.Actor`), which keys it on the actor (`testing/FR-1343`), and `inputs`, a function naming what it
  inspects outside this checkout, so a ledger row counts only while that stays
  the same (`nil` from the function means it cannot tell, and nothing is reused).

  `tier: :cheap` puts the step in the cheap tier of its gate run: every other
  step of the run needs every cheap step, so a cheap red skips the rest while
  each cheap step still reports (`testing/FR-1292`).

  A fix is `{:run, command}`, a command with no judgment that `mix
  gatehouse.fix` runs; `{:command, command}`, one a person decides to run;
  `{:edit, text}`, where to edit and what to put there; or `{:person,
  command}`, a command only a person may run, which makes the step's red a
  person's (`gates/FR-035`).

  `slot` names a budget kind: the step holds one of the run's lane slots and
  one of the machine's seats while it runs (`testing/FR-1115`), so it shares
  the machine with the suites' lanes instead of adding to them. `suites` marks
  a step that runs test suites: in a push gate it may need the steps whose
  output it reads and no more, so the steps it does not read run beside it.

  `budget_s` is the seconds the step may take before the gate prints a
  `budget:` warning; its status stays what its run gave (`gates/FR-027`).

  `reads:` and `tree:` only narrow the input key (`gates/FR-030`), never the
  diff plan or the arguments: `reads:` is `[content: globs, paths: globs]`, the
  files whose content enters the key and the files whose path alone does, for a
  step that carries a `scope:` and so cannot take `paths:`; `tree:` is the
  reason the key is the whole tree.

  `npm` lists the package directories (each holding a `package.json`) whose
  `node_modules` the step runs; the preflight of a run requires an unlocked
  package only when a step of that run lists its directory (`testing/FR-1236`).

  `load` is `:steady` for a step load cannot fail and `:sensitive` for one it
  can; `load/1` answers for a step that declares none (`testing/FR-1378`).

  `warns` names the change that ends the step's warning and its date, as
  `[change: "id", until: ~D[...]]`; `Gatehouse.Warns` judges it
  (`verification/FR-1176`).
  """
  @moduledoc tier: :public
  @enforce_keys [:name, :run, :fix]
  defstruct [
    :name,
    :run,
    :fix,
    :command,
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
          plan: ([Path.t()] -> :skip | {:run, [String.t()]} | {:warn, String.t()}) | nil,
          guards: :isolation | :security | nil,
          budget_s: number() | nil,
          actor: boolean(),
          npm: [String.t()],
          tier: :cheap | nil,
          load: :sensitive | :steady | nil,
          warns: [change: String.t(), until: Date.t()] | nil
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
