defmodule Gatehouse.OpenSpec.Metrics.Operations do
  @moduledoc """
  Waits, agent reliability and review quality (`verification/FR-1133`,
  design D5): `wait` events by what was waited on, open person items and
  the oldest one's age, each agent's latest `agent_reliability` summed per
  lane and per actor, the confirmed share of disposed review findings,
  and the defects review missed.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics

  @sums [resumes: "resumes", nudges: "nudges", stalls: "stalls"]

  @doc "`waits`, `person_items`, `reliability` and `review` for the window."
  @spec figures(map(), map()) :: map()
  def figures(ctx, defects) do
    %{
      waits: waits(ctx),
      person_items: person_items(ctx),
      reliability: reliability(ctx),
      review: review(ctx, defects)
    }
  end

  defp waits(ctx) do
    ctx.events
    |> Metrics.in_window(ctx.window, "wait")
    |> Enum.filter(&is_number(&1["data"]["ms"]))
    |> Enum.group_by(& &1["data"]["on"], & &1["data"]["ms"])
    |> Map.new(fn {on, ms} ->
      {on,
       %{
         count: length(ms),
         median_s: Metrics.quantile(ms, 0.5) / 1000,
         p90_s: Metrics.quantile(ms, 0.9) / 1000
       }}
    end)
  end

  # Each item's last state up to the window's end; open ones aged from
  # their last `opened`.
  defp person_items(ctx) do
    open =
      for %{"kind" => "person_item", "data" => %{"item" => item, "state" => state}} = e <-
            ctx.events,
          at = Metrics.at(e),
          DateTime.compare(at, ctx.window.to) == :lt,
          reduce: %{} do
        acc -> if state == "opened", do: Map.put(acc, item, at), else: Map.delete(acc, item)
      end

    oldest = Enum.min(Map.values(open), DateTime, fn -> nil end)
    %{open: map_size(open), oldest_days: oldest && DateTime.diff(ctx.window.to, oldest, :day)}
  end

  defp reliability(ctx) do
    latest =
      ctx.events
      |> Metrics.in_window(ctx.window, "agent_reliability")
      |> Enum.with_index()
      |> Enum.group_by(fn {e, _} -> e["data"]["agent"] end)
      |> Enum.map(fn {_agent, es} ->
        es |> Enum.max_by(fn {e, i} -> {e["data"]["seen"] || 0, i} end) |> elem(0)
      end)

    %{
      lanes: latest |> Enum.group_by(& &1["lane"]) |> Map.new(fn {k, es} -> {k, sums(es)} end),
      actors: latest |> Enum.group_by(& &1["actor"]) |> Map.new(fn {k, es} -> {k, sums(es)} end)
    }
  end

  defp sums(events) do
    data = Enum.map(events, & &1["data"])

    Map.merge(
      Map.new(@sums, fn {key, field} -> {key, Enum.sum_by(data, &number(&1[field]))} end),
      %{
        agents: length(data),
        handback_failed: Enum.count(data, &(&1["handback_failed"] == true)),
        never_ask_questions:
          data |> Enum.filter(&(&1["never_ask"] == true)) |> Enum.sum_by(&number(&1["questions"]))
      }
    )
  end

  defp number(n) when is_integer(n), do: n
  defp number(_), do: 0

  defp review(ctx, defects) do
    reviews = Metrics.in_window(ctx.events, ctx.window, ~w(review review_finding))

    last =
      for %{"kind" => "review_disposition", "data" => %{"finding" => f, "disposition" => d}} <-
            Metrics.in_window(ctx.events, ctx.window, "review_disposition"),
          into: %{},
          do: {f, d}

    confirmed = Enum.count(last, fn {_f, d} -> d == "confirmed" end)
    dismissed = Enum.count(last, fn {_f, d} -> d == "dismissed" end)
    reviewed = MapSet.new(reviews, & &1["lane"])

    %{
      confirmed: confirmed,
      dismissed: dismissed,
      share: if(confirmed + dismissed > 0, do: confirmed / (confirmed + dismissed)),
      misses:
        Enum.count(reviewed, &missed?(ctx.events, reviews, &1)) +
          Enum.count(defects.attributed, &MapSet.member?(reviewed, &1.lane))
    }
  end

  # A lane whose review blocked nothing and whose next gate run failed or
  # whose next landing came back.
  defp missed?(events, reviews, lane) do
    mine = Enum.filter(reviews, &(&1["lane"] == lane))
    last = List.last(mine)["id"]
    next = events |> Enum.drop_while(&(&1["id"] != last)) |> Enum.drop(1) |> next_outcome(lane)

    not Enum.any?(mine, &blocking?/1) and next != nil and
      (Metrics.failed?(next) or next["data"]["state"] == "returned")
  end

  defp next_outcome(events, lane),
    do: Enum.find(events, &(&1["lane"] == lane and &1["kind"] in ~w(gate_run land)))

  # A blocking `review_finding`, or a `review` that counted blocking ones.
  defp blocking?(%{"data" => %{"blocking" => true}}), do: true
  defp blocking?(%{"data" => %{"blocking" => n}}) when is_integer(n), do: n > 0
  defp blocking?(_event), do: false
end
