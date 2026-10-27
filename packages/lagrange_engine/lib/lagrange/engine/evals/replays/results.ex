defmodule Lagrange.Engine.Evals.Replays.Results do
  @moduledoc """
  What a replay's page shows (`admin-console/FR-031`): each pair with both
  runs' figures, the preferences totalled, and per arm the runs finished,
  completed, and their median cost and duration.
  """
  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Evals.Experiments.Figures

  @choices [:a, :b, :same, :both_bad]

  @doc "The page's figures for `replay`."
  @spec for_replay(Lagrange.Engine.Evals.Replay.t()) :: map()
  def for_replay(replay) do
    pairs = Engine.replay_pairs!(replay.id, authorize?: false)
    ids = pairs |> Enum.flat_map(&[&1.run_a_id, &1.run_b_id]) |> Enum.reject(&is_nil/1)
    runs = runs(ids)
    costs = Figures.run_costs(ids)
    figures = &run(Map.get(runs, &1), costs)

    pairs = Enum.map(pairs, &%{pair: &1, a: figures.(&1.run_a_id), b: figures.(&1.run_b_id)})

    %{
      pairs: pairs,
      preferences: preferences(pairs),
      arms: %{a: arm(Enum.map(pairs, & &1.a)), b: arm(Enum.map(pairs, & &1.b))}
    }
  end

  defp runs([]), do: %{}

  defp runs(ids) do
    Run
    |> Ash.Query.filter(id in ^ids)
    |> Ash.Query.select([:id, :state, :terminal_cause, :started_at, :terminated_at])
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.id, &1})
  end

  defp run(nil, _costs), do: nil

  defp run(run, costs) do
    %{
      id: run.id,
      state: run.state,
      terminal_cause: run.terminal_cause,
      finished?: run.state in Run.terminal_states(),
      cost: Map.get(costs, run.id, 0.0),
      duration_ms: duration(run)
    }
  end

  defp duration(%{started_at: %DateTime{} = from, terminated_at: %DateTime{} = to}),
    do: DateTime.diff(to, from, :millisecond)

  defp duration(_unfinished), do: nil

  # The replay's pairs, already read for the page: one per golden set item.
  defp preferences(pairs) do
    counts = Enum.frequencies_by(pairs, & &1.pair.preference)
    Map.new(@choices, &{&1, Map.get(counts, &1, 0)})
  end

  defp arm(runs) do
    finished = Enum.filter(runs, &(&1 && &1.finished?))

    %{
      runs: Enum.count(runs, & &1),
      finished: length(finished),
      completed: Enum.count(finished, &(&1.state == :completed)),
      median_cost: median(Enum.map(finished, & &1.cost)),
      median_ms: median(finished |> Enum.map(& &1.duration_ms) |> Enum.reject(&is_nil/1))
    }
  end

  defp median([]), do: nil
  defp median(values), do: Figures.median(values)
end
