defmodule Gatehouse.OpenSpec.Metrics.Cost do
  @moduledoc """
  Cost per accepted landed task, per change, per task class and as
  overhead (`verification/FR-1132`, design D4, D8 and D9), from the
  `agent_usage` and `loop_turn` events. Orchestrator spend and spend that
  names no change is overhead; the north-star divides the window's whole
  spend by its accepted landed tasks.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics

  @kinds ~w(agent_usage loop_turn)
  @tokens ~w(input cache_write cache_read output)
  @keep_days 14

  @type cost :: %{usd: float(), unpriced: non_neg_integer(), tokens: %{String.t() => integer()}}

  @doc "The window's cost figures."
  @spec figures(map()) :: map()
  def figures(ctx) do
    usage = for %{"kind" => kind} = e <- ctx.events, kind in @kinds, do: e
    window = Enum.filter(usage, &Metrics.within?(Metrics.at(&1), ctx.window))
    {overhead, work} = Enum.split_with(window, &overhead?/1)
    tasks = tasks(ctx, usage)
    accepted = Enum.count(tasks, fn {_key, t} -> t.accepted end)
    total = sum(window)

    %{
      tasks: tasks,
      changes: work |> Enum.group_by(& &1["change"]) |> Map.new(fn {c, es} -> {c, sum(es)} end),
      classes: classes(ctx, work),
      overhead: sum(overhead),
      total: total,
      landed: map_size(tasks),
      accepted: accepted,
      provisional: Enum.count(tasks, fn {_key, t} -> t.accepted and t.provisional end),
      per_task: if(accepted > 0, do: total.usd / accepted)
    }
  end

  @doc "A cost as the report prints it: `2.00`, or `>= 2.00 (1 unpriced)`."
  @spec text(cost()) :: String.t()
  def text(%{usd: usd, unpriced: 0}), do: money(usd)
  def text(%{usd: usd, unpriced: n}), do: ">= #{money(usd)} (#{n} unpriced)"

  @doc false
  @spec money(number()) :: String.t()
  def money(usd), do: :erlang.float_to_binary(usd / 1, decimals: 2)

  defp overhead?(e), do: e["actor"] == "orchestrator" or e["change"] in [nil, ""]

  # Each task a landing in the window ticked, as "change/task", with its
  # spend up to the window's end, class, and whether it is accepted.
  defp tasks(ctx, usage) do
    spent = Enum.filter(usage, &(not overhead?(&1) and before?(&1, ctx.window.to)))

    for landing <- Metrics.landings(ctx), {change, task} <- landing.ticks, into: %{} do
      mine = Enum.filter(spent, &(&1["change"] == change and &1["task"] == task))

      {"#{change}/#{task}",
       Map.merge(sum(mine), %{
         class: class(ctx, change, task),
         accepted: accepted?(ctx, change, landing),
         provisional: DateTime.diff(ctx.now, landing.at, :day) < @keep_days
       })}
    end
  end

  defp before?(e, to) do
    case Metrics.at(e) do
      nil -> false
      at -> DateTime.compare(at, to) == :lt
    end
  end

  # Landed, not reverted within 14 days, and accepted by a person when critical.
  defp accepted?(ctx, change, landing) do
    reverted =
      Enum.any?(ctx.history, fn c ->
        Metrics.same_sha?(c.reverts, landing.sha) and
          DateTime.diff(c.at, landing.at, :day) <= @keep_days
      end)

    critical = get_in(ctx.changes, [change, :blast_radius]) == "critical"
    not reverted and (not critical or landing.accepted)
  end

  defp classes(ctx, work) do
    work
    |> Enum.filter(& &1["task"])
    |> Enum.group_by(&class(ctx, &1["change"], &1["task"]))
    |> Map.new(fn {class, es} -> {class, sum(es)} end)
  end

  defp class(ctx, change, task), do: get_in(ctx.changes, [change, :classes, task]) || "unclassed"

  @doc false
  @spec sum([map()]) :: cost()
  def sum(events) do
    %{
      usd: Enum.sum_by(events, &(usd(&1) || 0)) / 1,
      unpriced: Enum.count(events, &(usd(&1) == nil)),
      tokens: Map.new(@tokens, fn k -> {k, Enum.sum_by(events, &count(&1, k))} end)
    }
  end

  defp usd(e) do
    case e["data"]["usd"] do
      n when is_number(n) -> n
      _ -> nil
    end
  end

  defp count(e, key) do
    case e["data"][key] do
      n when is_integer(n) -> n
      _ -> 0
    end
  end
end
