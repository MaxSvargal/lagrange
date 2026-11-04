defmodule Lagrange.Observability.Supervisor do
  @moduledoc """
  The node's observability processes (`observability/FR-001`, `FR-005`):
  the rollup reporter, the queue-depth poller and the step-cost handler.
  `config :lagrange_observability, Lagrange.Observability.Supervisor` turns each off.
  """
  @moduledoc tier: :public
  use Supervisor

  @doc "Starts the supervisor, or answers `:ignore` when the node already runs it."
  def start_link(opts) do
    case Supervisor.start_link(__MODULE__, opts, name: __MODULE__) do
      {:error, {:already_started, _pid}} -> :ignore
      started -> started
    end
  end

  @impl Supervisor
  def init(_opts) do
    config = Lagrange.Config.get_env(:lagrange_observability, __MODULE__, [])

    Lagrange.Observability.StepCost.init_cache()
    if Keyword.get(config, :step_cost?, true), do: Lagrange.Observability.StepCost.attach()

    children =
      reporter(Keyword.get(config, :rollups?, true)) ++
        poller(Keyword.get(config, :queue_depth_ms, 30_000))

    Supervisor.init(children, strategy: :one_for_one)
  end

  defp reporter(false), do: []

  defp reporter(true),
    do: [{Lagrange.Observability.RollupReporter, flush_ms: 15_000, funnels?: true}]

  defp poller(nil), do: []

  defp poller(period),
    do: [
      {:telemetry_poller,
       measurements: [{Lagrange.Observability.QueueDepth, :measure, []}],
       period: period,
       init_delay: period,
       name: Lagrange.Observability.QueueDepth}
    ]
end
