defmodule Gatehouse.OpenSpec.Metrics.Defects do
  @moduledoc """
  Escaped defects (`verification/FR-1131`, design D3 and D10): a blocking
  step `ok` on a first-parent head of the base and failed on the next head
  it ran on, unless a `step_flake` cleared the failure, its outcome was
  `environment` or every test it failed was quarantined; and a revert of a
  landing. One landing between the heads takes the defect; several make it
  ambiguous, counted once and attributed to none.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics

  @doc "`%{total, attributed, ambiguous}` for the heads and reverts in the window."
  @spec figures(map()) :: map()
  def figures(ctx) do
    index = ctx.history |> Enum.with_index() |> Map.new(fn {c, i} -> {c.sha, i} end)
    marks = Metrics.flake_marks(ctx.events, "gate_step", &failed_step/1)
    quarantined = quarantined(ctx.events)

    steps =
      for %{"kind" => "gate_step"} = e <- ctx.events,
          i = position(index, e["sha"]),
          do: {e, i}

    defects =
      steps
      |> Enum.group_by(fn {e, _} -> {e["data"]["gate"], e["data"]["step"]} end)
      |> Enum.flat_map(fn {_key, runs} -> breaks(runs, marks, quarantined, ctx) end)
      |> Kernel.++(reverts(ctx))
      |> Enum.filter(&Metrics.within?(Enum.at(ctx.history, &1.to).at, ctx.window))
      |> Enum.map(&attribute(&1, ctx.history))

    %{
      total: length(defects),
      attributed: Enum.filter(defects, & &1.landing),
      ambiguous: Enum.reject(defects, & &1.landing)
    }
  end

  # Envelope and history shas are both full, so a lookup is exact.
  defp position(index, sha), do: Map.get(index, sha)

  # The `ok` to failed transitions of one step, in commit order.
  defp breaks(runs, marks, quarantined, ctx) do
    runs
    |> Enum.sort_by(fn {_e, i} -> i end)
    |> Enum.reduce({nil, []}, fn {e, i}, {last, found} ->
      cond do
        Metrics.passed?(e) ->
          {{:ok, i}, found}

        not Metrics.failed?(e) or excused?(e, marks, quarantined, Enum.at(ctx.history, i)) ->
          {last, found}

        match?({:ok, from} when from < i, last) ->
          {:ok, from} = last
          {{:failed, i}, [defect(e, from, i) | found]}

        true ->
          {{:failed, i}, found}
      end
    end)
    |> elem(1)
  end

  defp defect(e, from, to),
    do: %{kind: "step", gate: e["data"]["gate"], step: e["data"]["step"], from: from, to: to}

  defp excused?(e, marks, quarantined, commit) do
    data = e["data"]

    MapSet.member?(marks, {e["id"], data["step"]}) or
      "environment" in [
        data["status"],
        data["outcome"]
      ] or quarantined?(List.wrap(data["tests"]), quarantined, commit.at)
  end

  defp failed_step(e), do: if(Metrics.failed?(e), do: [e["data"]["step"]], else: [])

  # Test key to the last day its quarantine holds.
  defp quarantined(events) do
    for %{"kind" => "quarantined", "data" => %{"test" => test, "expiry" => expiry}} <- events,
        {:ok, date} <- [Date.from_iso8601(to_string(expiry))],
        reduce: %{} do
      acc -> Map.update(acc, test, date, &Enum.max([&1, date], Date))
    end
  end

  defp quarantined?([], _quarantined, _at), do: false

  defp quarantined?(tests, quarantined, at) do
    Enum.all?(tests, fn test ->
      case quarantined[test] do
        nil -> false
        until -> Date.compare(DateTime.to_date(at), until) != :gt
      end
    end)
  end

  defp reverts(ctx) do
    for {commit, i} <- Enum.with_index(ctx.history),
        commit.reverts,
        from = Enum.find_index(ctx.history, &Metrics.same_sha?(&1.sha, commit.reverts)),
        do: %{kind: "revert", gate: nil, step: nil, from: from - 1, to: i, reverted: from}
  end

  defp attribute(%{kind: "revert", reverted: at} = defect, history) do
    landing = Enum.at(history, at)
    defect |> Map.drop([:reverted]) |> finish(history, [landing])
  end

  defp attribute(defect, history) do
    between = Enum.slice(history, (defect.from + 1)..defect.to//1)

    case Enum.filter(between, &Metrics.landing?/1) do
      [] -> finish(defect, history, between)
      landings -> finish(defect, history, landings)
    end
  end

  defp finish(defect, history, candidates) do
    landing =
      case candidates do
        [one] -> one
        _ -> nil
      end

    Map.merge(defect, %{
      from: if(defect.from >= 0, do: Enum.at(history, defect.from).sha),
      to: Enum.at(history, defect.to).sha,
      landing: landing && landing.sha,
      lane: landing && landing.lane,
      candidates: for(c <- candidates, do: %{sha: c.sha, lane: c.lane})
    })
  end
end
