defmodule Lagrange.Observability.Metrics do
  @moduledoc """
  The metric list derived from the catalog (`observability/FR-001`): one
  set per declaration, tagged only by bounded values.
  """
  @moduledoc tier: :internal

  import Telemetry.Metrics

  alias Lagrange.Observability.AlertRule
  alias Lagrange.Observability.Catalog
  alias Lagrange.Observability.Names

  @buckets [5, 10, 25, 50, 100, 250, 500, 1_000, 2_500, 5_000, 10_000, 30_000, 60_000]
  @ms {:native, :millisecond}

  @doc "The default duration buckets, in milliseconds."
  @spec buckets() :: [pos_integer()]
  def buckets, do: @buckets

  @doc "Every derived metric."
  @spec all() :: [Telemetry.Metrics.t()]
  def all do
    thresholds = AlertRule.thresholds()

    Enum.flat_map(Catalog.entries(), &for_entry(&1, thresholds)) ++
      [
        counter(Names.name([:lagrange, :observability, :reporter], :errors),
          event_name: [:lagrange, :observability, :reporter],
          reporter_options: [nav: "observability"]
        )
      ]
  end

  defp for_entry(%{kind: kind, prefix: prefix} = entry, thresholds)
       when kind in [:action, :run, :step, :model, :tool, :port, :effect] do
    stop = prefix ++ [:stop]
    opts = [event_name: stop, reporter_options: [nav: nav(entry)]]
    target = Names.name(prefix, :x) |> String.trim_trailing(".x")

    [
      counter(Names.name(prefix, :count), opts),
      counter(Names.name(prefix, :errors), [keep: &(&1[:outcome] == :error)] ++ opts),
      distribution(
        Names.name(prefix, :duration),
        [
          measurement: :duration,
          unit: @ms,
          reporter_options: [nav: nav(entry), buckets: buckets(Map.get(thresholds, target, []))]
        ] ++ Keyword.take(opts, [:event_name])
      )
    ] ++ extra(entry, opts)
  end

  defp for_entry(%{kind: :check, prefix: prefix} = entry, _thresholds),
    do: [
      counter(Names.name(prefix, :verdicts),
        event_name: prefix ++ [:verdict],
        tags: [:verdict],
        reporter_options: [nav: nav(entry)]
      )
    ]

  defp for_entry(%{kind: :gate, prefix: prefix} = entry, _thresholds) do
    opts = [event_name: prefix ++ [:answered], reporter_options: [nav: nav(entry)]]

    [
      counter(Names.name(prefix, :answers), [tags: [:decision]] ++ opts),
      distribution(Names.name(prefix, :ask), [measurement: :ask, unit: :millisecond] ++ opts)
    ]
  end

  defp for_entry(%{kind: :edit, prefix: prefix} = entry, _thresholds),
    do: [
      distribution(Names.name(prefix, :edit_size),
        event_name: prefix ++ [:stop],
        measurement: :size,
        reporter_options: [nav: nav(entry)]
      )
    ]

  defp for_entry(%{kind: :queue, prefix: prefix}, _thresholds),
    do:
      for(
        measure <- Names.measures(:queue),
        do:
          last_value(Names.name(prefix, measure),
            event_name: prefix,
            measurement: measure,
            reporter_options: [nav: "queues"]
          )
      )

  defp for_entry(%{kind: :health, prefix: prefix}, _thresholds),
    do: [
      last_value(Names.name([:lagrange, :health], :stuck_runs),
        event_name: prefix,
        measurement: :stuck_runs
      ),
      last_value(Names.name([:lagrange, :health], :failed_compensations),
        event_name: prefix,
        measurement: :failed_compensations
      ),
      last_value(Names.name([:lagrange, :health], :effect_delivery_lag),
        event_name: prefix,
        measurement: :effect_delivery_lag_ms,
        unit: :millisecond
      )
    ]

  defp for_entry(%{kind: :funnel, prefix: prefix}, _thresholds),
    do: [
      counter(Names.name(prefix, :count), event_name: prefix, reporter_options: [nav: "funnels"])
    ]

  defp for_entry(%{kind: :experiment, prefix: prefix}, _thresholds),
    do: [
      counter(Names.name(prefix ++ [:enrolled], :count),
        event_name: prefix ++ [:enrolled],
        tags: [:experiment, :variant],
        reporter_options: [nav: "experiments"]
      ),
      counter(Names.name(prefix ++ [:goal], :count),
        event_name: prefix ++ [:goal],
        tags: [:experiment, :variant, :goal],
        reporter_options: [nav: "experiments"]
      )
    ]

  defp extra(%{kind: :step, prefix: prefix}, opts) do
    nav = Keyword.fetch!(opts, :reporter_options)

    [
      counter(Names.name(prefix, :retries),
        event_name: prefix ++ [:stop],
        keep: &((&1[:attempt] || 1) > 1),
        reporter_options: nav
      ),
      distribution(Names.name(prefix, :wait),
        event_name: prefix ++ [:waited],
        measurement: :wait,
        unit: :millisecond,
        reporter_options: nav
      ),
      sum(Names.name(prefix, :cost),
        event_name: prefix ++ [:cost],
        measurement: :usd,
        tags: [:model],
        reporter_options: nav
      )
    ]
  end

  defp extra(%{kind: :model, prefix: prefix}, opts) do
    nav = Keyword.fetch!(opts, :reporter_options)

    for measure <- [:input_tokens, :output_tokens],
        do:
          sum(Names.name(prefix, measure),
            event_name: prefix ++ [:stop],
            measurement: measure,
            tags: [:model],
            reporter_options: nav
          )
  end

  defp extra(_entry, _opts), do: []

  defp buckets(thresholds), do: Enum.sort(Enum.uniq(@buckets ++ thresholds))

  defp nav(%{kind: :action, target: {domain, _resource, _action}}), do: "action: #{domain}"
  defp nav(%{kind: :port}), do: "ports"
  defp nav(%{kind: :effect}), do: "effects"
  defp nav(%{flow: flow}) when not is_nil(flow), do: "flow: #{flow}"
  defp nav(_entry), do: "platform"
end
