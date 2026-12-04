defmodule Lagrange.Loop.SeatWait do
  @moduledoc """
  A run parked on the heavy seat (`coding-loop/FR-1511`): its gate's wait for
  the seat ran out, so it waits with the kind `heavy_run` and an orchestrator
  item. `answer/2` records `resume` by `rule:heavy_run` for each such run, for
  the delivery of the next watch tick or `run --from` to run its gate again.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Decide
  alias Lagrange.Loop.Store.TaskRun

  @rule "rule:heavy_run"

  @doc "Who answers a seat wait: `rule:heavy_run`."
  @spec rule() :: String.t()
  def rule, do: @rule

  @doc "Records `resume` on each waiting `heavy_run` run of `root`, of `changes` when given."
  @spec answer(Path.t(), [String.t()] | nil) :: :ok
  def answer(root, changes \\ nil) do
    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state == :waiting and kind == "heavy_run")
    |> in_changes(changes)
    |> Ash.read!()
    |> Enum.each(fn run ->
      Decide.decide(root, {:run, run.id}, "resume",
        by: :orchestrator,
        person: @rule,
        surface: "watch"
      )
    end)
  end

  defp in_changes(query, nil), do: query
  defp in_changes(query, changes), do: Ash.Query.filter(query, change in ^changes)
end
