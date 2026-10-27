defmodule Lagrange.Observability.AlertRule do
  @moduledoc """
  Alert rules derived from declared objectives, with fast and slow burn
  windows (`observability/FR-005`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Observability.Declarations
  alias Lagrange.Observability.Names

  defstruct [:name, :target, :metric, :objective, :budget, windows: []]

  @type window :: %{burn: float(), long: pos_integer(), short: pos_integer()}
  @type t :: %__MODULE__{
          name: String.t(),
          target: String.t(),
          metric: String.t(),
          objective: {atom(), number()},
          budget: float(),
          windows: [window()]
        }

  @minute 60
  @windows [
    %{burn: 14.4, long: 60 * @minute, short: 5 * @minute},
    %{burn: 6.0, long: 360 * @minute, short: 30 * @minute}
  ]
  @percentiles [:p50, :p90, :p95, :p99]
  @health_lag_ms 5 * 60_000

  @doc "Every rule: one per declared objective, and the health rules."
  @spec all() :: [t()]
  def all do
    all = Declarations.all()

    flows =
      for flow <- all.flows,
          slo <- flow.slos,
          rule <- rules(flow_prefix(flow.name, slo.target), slo),
          do: rule

    actions =
      for resource <- all.resources,
          slo <- Lagrange.Resource.Objectives.slos(resource),
          rule <- rules(action_prefix(resource, slo.target), slo),
          do: rule

    flows ++ actions ++ health()
  end

  @doc "Each target's latency thresholds, for its histogram's buckets."
  @spec thresholds() :: %{String.t() => [pos_integer()]}
  def thresholds do
    for rule <- all(),
        match?({p, _} when p in @percentiles, rule.objective),
        reduce: %{} do
      acc ->
        Map.update(acc, rule.target, [elem(rule.objective, 1)], &[elem(rule.objective, 1) | &1])
    end
  end

  defp rules(prefix, slo) do
    target = Names.name(prefix, :x) |> String.trim_trailing(".x")
    base = String.replace_prefix(target, Names.namespace() <> ".", Names.namespace() <> ".slo.")

    latency =
      for p <- @percentiles,
          threshold = Map.get(slo, p),
          threshold != nil,
          do: %__MODULE__{
            name: "#{base}.latency.#{p}",
            target: target,
            metric: target <> ".duration",
            objective: {p, threshold},
            budget: 1 - percentile(p),
            windows: @windows
          }

    success =
      if slo.success,
        do: [
          %__MODULE__{
            name: "#{base}.success",
            target: target,
            metric: target <> ".errors",
            objective: {:success, slo.success},
            budget: 1 - slo.success,
            windows: @windows
          }
        ],
        else: []

    latency ++ success
  end

  defp health,
    do: [
      %__MODULE__{
        name: Names.name([:lagrange, :health], :effect_delivery_lag),
        target: Names.name([:lagrange], :health),
        metric: Names.name([:lagrange, :health], :effect_delivery_lag),
        objective: {:below, @health_lag_ms},
        budget: 0.0,
        windows: [%{burn: 1.0, long: 15 * @minute, short: 5 * @minute}]
      }
    ]

  defp percentile(:p50), do: 0.5
  defp percentile(:p90), do: 0.9
  defp percentile(:p95), do: 0.95
  defp percentile(:p99), do: 0.99

  defp flow_prefix(flow, nil), do: Names.prefix(:run, flow)
  defp flow_prefix(flow, step), do: Names.prefix(:step, {flow, step})

  defp action_prefix(resource, action),
    do:
      Names.prefix(
        :action,
        {Ash.Domain.Info.short_name(Ash.Resource.Info.domain(resource)),
         Ash.Resource.Info.short_name(resource), action}
      )
end
