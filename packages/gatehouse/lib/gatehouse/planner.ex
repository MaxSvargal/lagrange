defmodule Gatehouse.Planner do
  @moduledoc """
  Decides, from the changed paths, whether a scoped step runs and with which
  arguments: `:skip`, or `{:run, argv}`. The project names its planner under
  `planner:` in `.gatehouse.exs`; `Gatehouse.Planner.Whole` runs every step
  whole.
  """

  @callback plan(scope :: String.t(), changed :: [Path.t()]) :: :skip | {:run, [String.t()]}

  @doc "Whether `step` is scoped by the diff: it declares `paths:` or a `scope:`."
  def scoped?(%Gatehouse.Step{paths: paths, scope: scope}), do: is_list(paths) or is_binary(scope)

  @doc """
  `:skip` or `{:run, argv}` for `step` on the `changed` paths: a step with
  `paths:` runs, whole, when a changed path matches one of its globs; a step
  with a `scope:` asks `planner`; any other step runs whole.
  """
  @spec plan(Gatehouse.Step.t(), [Path.t()], (String.t(), [Path.t()] ->
                                                :skip | {:run, [String.t()]})) ::
          :skip | {:run, [String.t()]}
  def plan(%Gatehouse.Step{paths: paths}, changed, _planner) when is_list(paths) do
    regex = Gatehouse.Glob.to_regex(paths)
    if Enum.any?(changed, &Regex.match?(regex, &1)), do: {:run, []}, else: :skip
  end

  def plan(%Gatehouse.Step{scope: scope}, changed, planner) when is_binary(scope),
    do: planner.(scope, changed)

  def plan(_step, _changed, _planner), do: {:run, []}

  @doc "The configured planner as a function, `Gatehouse.Planner.Whole` when none is set."
  def function(config) do
    module = Keyword.get(config, :planner, Gatehouse.Planner.Whole)
    &module.plan/2
  end
end

defmodule Gatehouse.Planner.Whole do
  @moduledoc "The planner that runs every step whole."
  @behaviour Gatehouse.Planner

  @impl true
  def plan(_scope, _changed), do: {:run, []}
end
