defmodule Lagrange.Engine.Preconditions do
  @moduledoc "Which of a run's declared preconditions it does not meet now (`engine/FR-435`)."
  @moduledoc tier: :internal

  alias Lagrange.Engine.Check.Verdict
  alias Lagrange.Engine.Checks

  @doc "The names among `names` whose check fails or cannot run on `run`."
  @spec unmet(Lagrange.Engine.Run.t(), atom() | [atom()], keyword()) :: [atom()]
  def unmet(run, names, opts \\ []) do
    for name <- List.wrap(names),
        %Verdict{verdict: verdict} <- [Checks.judge_named(run, name, opts[:scope])],
        verdict != :passed,
        do: name
  end
end
