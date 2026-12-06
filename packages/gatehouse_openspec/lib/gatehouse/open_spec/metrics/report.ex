defmodule Gatehouse.OpenSpec.Metrics.Report do
  @moduledoc """
  The weekly report's figures and text (`verification/FR-1134`, design
  D6): each week's summary per repository, their total, the metric values
  with the thin-week rule (under 5 landings a figure is its landing count,
  not a value), the data-quality counts, and the printed lines.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics
  alias Gatehouse.OpenSpec.Metrics.{Cost, Predictions, Slow, Targets}

  @thin 5
  @metrics [
    {"usd_per_task", "USD per accepted task"},
    {"lead_time_median", "lead time median (min)"},
    {"lead_time_p90", "lead time p90 (min)"},
    {"escaped_per_10", "escaped per 10 landings"},
    {"flakes_per_100", "flakes per 100 test runs"}
  ]
  @north ~w(usd_per_task lead_time_median lead_time_p90)

  @doc "The figures one week's total is built from."
  @spec summary(map()) :: map()
  def summary(figures) do
    %{
      landings: figures.landings,
      accepted: figures.cost.accepted,
      usd: figures.cost.total.usd,
      unpriced: figures.cost.total.unpriced,
      defects: figures.defects.total,
      leads: figures.leads,
      flakes: nil,
      test_runs: nil
    }
  end

  @doc "The sum of `summaries`, lead times pooled."
  @spec total([map()]) :: map()
  def total(summaries) do
    %{
      landings: Enum.sum_by(summaries, & &1.landings),
      accepted: Enum.sum_by(summaries, & &1.accepted),
      usd: Enum.sum_by(summaries, & &1.usd) / 1,
      unpriced: Enum.sum_by(summaries, & &1.unpriced),
      defects: Enum.sum_by(summaries, & &1.defects),
      leads: Enum.flat_map(summaries, & &1.leads),
      flakes: nil,
      test_runs: nil
    }
  end

  @doc """
  Each metric's value for a summary: a number, nil when unknown, or
  `{:thin, landings}` when fewer than 5 landings carry it.
  """
  @spec values(map()) :: %{String.t() => number() | nil | {:thin, non_neg_integer()}}
  def values(%{landings: n} = s) do
    thin = n < @thin

    %{
      "usd_per_task" => thin(thin, n, s.accepted > 0 && s.usd / s.accepted),
      "lead_time_median" => thin(thin, n, Metrics.quantile(s.leads, 0.5)),
      "lead_time_p90" => thin(thin, n, Metrics.quantile(s.leads, 0.9)),
      "escaped_per_10" => thin(thin, n, n > 0 && s.defects * 10 / n),
      "flakes_per_100" => s.test_runs && s.test_runs > 0 && s.flakes * 100 / s.test_runs
    }
    |> Map.new(fn {k, v} -> {k, if(v == false, do: nil, else: v)} end)
  end

  @doc "`values/1` as plain numbers: thin and unknown figures are nil."
  @spec numbers(map()) :: %{String.t() => number() | nil}
  def numbers(summary),
    do: Map.new(values(summary), fn {k, v} -> {k, if(is_number(v), do: v)} end)

  defp thin(true, n, _value), do: {:thin, n}
  defp thin(false, _n, value), do: value

  @doc "The data-quality counts of the raw `events` in `window`."
  @spec data([map()], Metrics.window()) :: map()
  def data(events, window) do
    rows = for e <- events, e["kind"] != "exclude", Metrics.within?(Metrics.at(e), window), do: e
    excluded = Gatehouse.Events.excluded(events)
    {test, live} = Enum.split_with(rows, &(&1["test"] == true))
    {gone, usable} = Enum.split_with(live, &MapSet.member?(excluded, &1["id"]))

    %{
      events: length(usable),
      test: length(test),
      excluded: length(gone),
      lane_known: Enum.count(usable, &(&1["lane"] not in [nil, ""])),
      inferred: Enum.count(usable, &(&1["ctx"] == "inferred")),
      imported: Enum.count(usable, &(&1["imported"] == true)),
      unpriced:
        Enum.count(usable, &(&1["kind"] == "agent_usage" and not is_number(&1["data"]["usd"])))
    }
  end

  @doc "The sum of data counts."
  @spec data_total([map()]) :: map()
  def data_total(counts),
    do: Enum.reduce(counts, fn c, acc -> Map.merge(acc, c, fn _k, a, b -> a + b end) end)

  @doc """
  The report's lines. `report` holds `week`, `labels` (the four weeks),
  `repos` (each `name`, `weeks` summaries and the last week's `figures`),
  `total` (four summaries), `data`, `unparsed` and `targets`.
  """
  @spec lines(map()) :: [String.t()]
  def lines(report) do
    values = Enum.map(report.total, &values/1)
    n = length(report.repos)
    last = for r <- report.repos, do: List.last(r.weeks)
    columns = if n > 1, do: last ++ [List.last(report.total)], else: last
    names = Enum.map(report.repos, & &1.name) ++ if(n > 1, do: ["total"], else: [])

    [
      "Week #{report.week}, list-price USD, #{n} #{if n == 1, do: "repository", else: "repositories"}",
      row("", names, "")
      | figure_lines(columns, List.last(values), report.targets)
    ] ++
      trend_lines(report.labels, values) ++
      table_lines(report.repos) ++
      slow_lines(report.repos) ++ [data_line(report)]
  end

  @doc "The report as one JSON-ready map, for the nightly rung."
  @spec json(map()) :: map()
  def json(report) do
    now = values(List.last(report.total))

    %{
      "week" => report.week,
      "repos" =>
        for r <- report.repos do
          r.name
          |> column(List.last(r.weeks))
          |> Map.put("slow", Slow.json(Map.get(r, :slow, [])))
        end,
      "total" => column("total", List.last(report.total)),
      "trends" =>
        Map.new(Enum.zip(report.labels, report.total), fn {l, s} -> {l, numbers(s)} end),
      "targets" =>
        for {metric, t} <- report.targets do
          %{
            "metric" => metric,
            "direction" => t.direction,
            "target" => t.target,
            "owner" => t.owner,
            "status" => Atom.to_string(Targets.check(t, now[metric]))
          }
        end,
      "data" => report.data
    }
  end

  defp column(name, summary),
    do: %{"name" => name, "landings" => summary.landings, "values" => numbers(summary)}

  defp figure_lines(columns, now, targets) do
    cols = Enum.map(columns, &values/1)
    {north, guard} = Enum.split_with(@metrics, fn {key, _} -> key in @north end)

    ["North-star"] ++
      Enum.map(north, &metric_line(&1, cols, now, targets)) ++
      ["Guardrails"] ++
      Enum.map(guard, &metric_line(&1, cols, now, targets)) ++
      [row("landings", Enum.map(columns, &Integer.to_string(&1.landings)), "")]
  end

  defp metric_line({key, label}, cols, now, targets) do
    target = List.keyfind(targets, key, 0)
    shown = for c <- cols, do: show(key, c[key])

    verdict =
      case target do
        nil -> ""
        {_, t} -> "target #{show(key, t.target)}  #{verdict(Targets.check(t, now[key]))}"
      end

    row(label, shown, verdict)
  end

  defp verdict(:ok), do: "ok"
  defp verdict(:missed), do: "MISSED"
  defp verdict(:none), do: "-"

  defp trend_lines(labels, values) do
    ["Trends, total", row("", Enum.map(labels, &String.slice(&1, -3, 3)), "")] ++
      for {key, label} <- @metrics,
          do: row(label, Enum.map(values, &short(key, &1[key])), "")
  end

  defp table_lines(repos) do
    Enum.flat_map(repos, fn %{name: name, figures: f} ->
      ["#{name}:"] ++
        lanes(f) ++
        waits(f) ++
        reliability(f) ++
        review(f) ++ cost(f) ++ defects(f) ++ delivery(f) ++ Predictions.lines(f)
    end)
  end

  defp slow_lines(repos),
    do: Enum.flat_map(repos, &Slow.lines(&1.name, Map.get(&1, :slow, [])))

  defp lanes(f) do
    for {lane, l} <- Enum.sort(f.lanes) do
      fp = l.first_pass
      r = l.rework

      "  lane #{lane}: lead #{show("lead_time_median", l.lead_min)} min, first pass " <>
        "#{fp.first}/#{fp.total} (#{fp.adjusted} after flakes), reverts #{r.reverts}, " <>
        "repairs #{r.repairs}, returned #{r.returned}, extra runs #{r.extra_runs}"
    end
  end

  defp waits(f) do
    items = f.person_items

    for(
      {on, w} <- Enum.sort(f.waits),
      do: "  wait #{on}: #{w.count}, median #{secs(w.median_s)} s, p90 #{secs(w.p90_s)} s"
    ) ++
      ["  person items open #{items.open}, oldest #{items.oldest_days || "-"} days"]
  end

  defp reliability(f) do
    for {lane, s} <- Enum.sort(f.reliability.lanes) do
      "  agents #{lane}: #{s.agents}, hand-back failed #{s.handback_failed}, resumes " <>
        "#{s.resumes}, nudges #{s.nudges}, never-ask questions #{s.never_ask_questions}, " <>
        "stalls #{s.stalls}"
    end
  end

  defp review(%{review: r}) do
    share = if r.share, do: :erlang.float_to_binary(r.share, decimals: 2), else: "-"

    [
      "  review confirmed share #{share} (#{r.confirmed}/#{r.confirmed + r.dismissed}), misses #{r.misses}"
    ]
  end

  defp cost(%{cost: c}) do
    [
      "  cost total #{Cost.text(c.total)}, overhead #{Cost.text(c.overhead)}, " <>
        "accepted #{c.accepted}/#{c.landed} (#{c.provisional} provisional)"
    ] ++
      for({change, cost} <- Enum.sort(c.changes), do: "  cost #{change}: #{Cost.text(cost)}")
  end

  defp defects(%{defects: d}) do
    for(
      x <- d.attributed,
      do:
        "  escaped #{x.kind} #{x.gate || ""} #{x.step || ""}: #{x.lane || "-"} #{short_sha(x.landing)}"
    ) ++
      for x <- d.ambiguous,
          do:
            "  escaped #{x.kind} ambiguous among #{Enum.map_join(x.candidates, " ", &short_sha(&1.sha))}"
  end

  defp delivery(%{
         reds: r,
         lane_setup: s,
         rewrites: rewrites,
         models: models,
         selection: sel
       }) do
    causes = Enum.map_join(Enum.sort(r.causes), ", ", fn {cause, n} -> "#{cause} #{n}" end)

    [
      "  reds #{r.total}: #{if causes == "", do: "-", else: causes}; " <>
        "false reds #{r.false_reds} of #{r.total}",
      "  lane setup #{s.count}, median #{secs(s.median_s)} s, p90 #{secs(s.p90_s)} s",
      "  " <> Gatehouse.Tests.Affected.share_line(sel)
    ] ++
      for({change, n} <- Enum.sort(rewrites), do: "  rewritten tasks #{change}: #{n}") ++
      for {model, m} <- Enum.sort(models) do
        per_task = if m.per_task, do: round(m.per_task), else: "-"
        "  tokens #{model}: #{m.tokens}, #{Cost.text(m)} USD, #{per_task} per landed task"
      end
  end

  defp data_line(%{data: d, unparsed: unparsed}) do
    "Data        events #{d.events}; lane known #{pct(d.lane_known, d.events)}; " <>
      "actor inferred #{pct(d.inferred, d.events)}; imported #{d.imported}; " <>
      "excluded #{d.excluded}; test rows skipped #{d.test}; " <>
      "sessions unparsed #{unparsed || "n/a"}; unpriced usage #{d.unpriced}"
  end

  defp row(label, cols, tail) do
    String.pad_trailing("  " <> label, 30) <>
      Enum.map_join(cols, &String.pad_leading(&1, 12)) <>
      if(tail == "", do: "", else: "   " <> tail)
  end

  defp show(_key, {:thin, n}), do: "#{n} landings"
  defp show(_key, nil), do: "n/a"
  defp show("usd_per_task", v), do: Cost.money(v)
  defp show("lead_time" <> _, v), do: Integer.to_string(round(v))
  defp show(_key, v), do: :erlang.float_to_binary(v / 1, decimals: 1)

  defp short(_key, {:thin, _}), do: "-"
  defp short(key, v), do: show(key, v)

  defp secs(nil), do: "-"
  defp secs(s), do: Targets.text(Float.round(s / 1, 1))

  defp pct(_part, 0), do: "-"
  defp pct(part, whole), do: "#{round(part * 100 / whole)}%"

  defp short_sha(nil), do: "-"
  defp short_sha(sha), do: String.slice(sha, 0, 9)
end
