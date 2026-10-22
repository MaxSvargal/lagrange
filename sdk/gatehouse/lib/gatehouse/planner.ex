defmodule Gatehouse.Planner do
  @moduledoc """
  Decides, from the changed paths, whether a scoped step runs and with which
  arguments: `:skip`, or `{:run, argv}`. The project names its planner under
  `planner:` in `.gatehouse.exs`; `Gatehouse.Planner.Whole` runs every step
  whole.
  """

  @callback plan(scope :: String.t(), changed :: [Path.t()]) :: :skip | {:run, [String.t()]}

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
