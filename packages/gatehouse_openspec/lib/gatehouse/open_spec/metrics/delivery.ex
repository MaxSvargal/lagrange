defmodule Gatehouse.OpenSpec.Metrics.Delivery do
  @moduledoc """
  The delivery figures the console reads (`verification/FR-1351` to
  `FR-1354`): the window's red gate runs by cause with the false reds
  apart, the lane setup times, the task lines rewritten after a change's
  lane started, the tokens per landed task by model, and the precommits
  that selected every test file (`testing/FR-1594`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.OpenSpec.Metrics.Cost

  @classes %{"lost" => "lost", "env" => "environment", "load" => "overload"}

  @doc "`reds`, `lane_setup`, `rewrites`, `models` and `selection` for the window; `cost` its `Cost` figures."
  @spec figures(map(), map()) :: map()
  def figures(ctx, cost) do
    %{
      reds: reds(ctx),
      lane_setup: lane_setup(ctx),
      rewrites: rewrites(ctx),
      models: models(ctx, cost),
      selection: selection(ctx)
    }
  end

  defp selection(ctx) do
    ctx.events
    |> Metrics.in_window(ctx.window, "gate_run")
    |> Enum.filter(&(&1["data"]["gate"] == "precommit"))
    |> Enum.map(& &1["data"]["selected"])
    |> Gatehouse.Tests.Affected.whole_share()
  end

  defp lane_setup(ctx) do
    totals =
      for e <- Metrics.in_window(ctx.events, ctx.window, "lane_setup"),
          is_number(e["data"]["total_s"]),
          do: e["data"]["total_s"]

    %{
      count: length(totals),
      median_s: Metrics.quantile(totals, 0.5),
      p90_s: Metrics.quantile(totals, 0.9)
    }
  end

  # verification/FR-1353: task lines rewritten in the window after the
  # change's first `lane_started`.
  defp rewrites(ctx) do
    started =
      for %{"kind" => "lane_started", "change" => change} = e <- ctx.events,
          is_binary(change),
          at = Metrics.at(e),
          reduce: %{} do
        acc -> Map.update(acc, change, at, &Enum.min([&1, at], DateTime))
      end

    for commit <- ctx.history,
        Metrics.within?(commit.at, ctx.window),
        {change, _task} <- commit.rewrites,
        from = started[change],
        DateTime.compare(commit.at, from) == :gt,
        reduce: %{} do
      acc -> Map.update(acc, change, 1, &(&1 + 1))
    end
  end

  # verification/FR-1354: each model's `agent_usage` in the window, and its
  # tokens over the window's landed tasks.
  defp models(ctx, cost) do
    ctx.events
    |> Metrics.in_window(ctx.window, "agent_usage")
    |> Enum.group_by(&(&1["model"] || "unknown"))
    |> Map.new(fn {model, events} ->
      sum = Cost.sum(events)
      tokens = Enum.sum(Map.values(sum.tokens))
      per_task = if cost.landed > 0, do: tokens / cost.landed
      {model, Map.merge(sum, %{tokens: tokens, per_task: per_task})}
    end)
  end

  defp reds(ctx) do
    marks = Metrics.flake_marks(ctx.events, "gate_run", &List.wrap(&1["data"]["failed"]))
    trees = trees(ctx.events)

    {causes, _greens} =
      for %{"kind" => "gate_run", "data" => data} = run <- ctx.events,
          reduce: {[], %{}} do
        {causes, greens} ->
          key = if tree = trees[place(run)], do: {data["gate"], tree}

          cond do
            Metrics.passed?(run) and key != nil ->
              {causes,
               Map.update(greens, key, MapSet.new([data["env"]]), &MapSet.put(&1, data["env"]))}

            data["status"] in ~w(failed environment) and
                Metrics.within?(Metrics.at(run), ctx.window) ->
              {[cause(run, marks, Map.get(greens, key, MapSet.new())) | causes], greens}

            true ->
              {causes, greens}
          end
      end

    causes = Enum.frequencies(causes)
    total = Enum.sum(Map.values(causes))
    false_reds = Map.get(causes, "flaky", 0) + Map.get(causes, "overload", 0)

    %{
      causes: causes,
      total: total,
      false_reds: false_reds,
      false_share: if(total > 0, do: false_reds / total)
    }
  end

  defp cause(run, marks, greens) do
    data = run["data"]
    failed = List.wrap(data["failed"])
    env = data["env"]

    cond do
      class = @classes[data["class"]] -> class
      data["status"] == "environment" -> "environment"
      failed != [] and Enum.all?(failed, &MapSet.member?(marks, {run["id"], &1})) -> "flaky"
      env != nil and Enum.any?(greens, &(&1 not in [nil, env])) -> "drift"
      true -> "defect"
    end
  end

  # ⚠️ One record call stamps a run's steps with one time, so the run's tree is its steps'.
  defp trees(events) do
    for %{"kind" => "gate_step", "data" => %{"tree" => tree}} = e <- events,
        is_binary(tree),
        into: %{},
        do: {place(e), tree}
  end

  defp place(e), do: {e["lane"], e["data"]["gate"], e["at"]}
end
