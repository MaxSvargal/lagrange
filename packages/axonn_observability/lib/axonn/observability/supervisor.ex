defmodule Axonn.Observability.Supervisor do
  @moduledoc """
  The node's observability processes (`observability/FR-001`, `FR-005`):
  the rollup reporter, the queue-depth poller and the step-cost handler.
  `config :axonn_observability, Axonn.Observability.Supervisor` turns each off.
  """
  use Supervisor

  @doc false
  def start_link(opts), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl Supervisor
  def init(_opts) do
    config = Axonn.Config.get_env(:axonn_observability, __MODULE__, [])

    Axonn.Observability.StepCost.init_cache()
    if Keyword.get(config, :step_cost?, true), do: Axonn.Observability.StepCost.attach()

    children =
      reporter(Keyword.get(config, :rollups?, true)) ++
        poller(Keyword.get(config, :queue_depth_ms, 30_000))

    Supervisor.init(children, strategy: :one_for_one)
  end

  defp reporter(false), do: []

  defp reporter(true),
    do: [{Axonn.Observability.RollupReporter, flush_ms: 15_000, funnels?: true}]

  defp poller(nil), do: []

  defp poller(period),
    do: [
      {:telemetry_poller,
       measurements: [{Axonn.Observability.QueueDepth, :measure, []}],
       period: period,
       init_delay: period,
       name: Axonn.Observability.QueueDepth}
    ]
end
