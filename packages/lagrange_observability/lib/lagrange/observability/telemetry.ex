defmodule Lagrange.Observability.Telemetry do
  @moduledoc """
  The metrics a dashboard shows (`platform/FR-094`): Phoenix, the VM and the
  repo's queries, every derived platform metric, and the `metrics/0` of each
  `config :lagrange_observability, :telemetry_modules` module that has one.
  Mount it with `live_dashboard "/dashboard", metrics: Lagrange.Observability.Telemetry`.
  The VM's numbers come from `telemetry_poller`'s default poller, so nothing here
  starts a process.
  """
  @moduledoc tier: :public

  import Telemetry.Metrics

  alias Lagrange.Observability.Catalog

  @native_ms {:native, :millisecond}

  @phoenix_events [
    [:phoenix, :endpoint, :start],
    [:phoenix, :endpoint, :stop],
    [:phoenix, :router_dispatch, :start],
    [:phoenix, :router_dispatch, :exception],
    [:phoenix, :router_dispatch, :stop],
    [:phoenix, :socket_connected],
    [:phoenix, :socket_drain],
    [:phoenix, :channel_joined],
    [:phoenix, :channel_handled_in]
  ]

  @vm_events [[:vm, :memory], [:vm, :total_run_queue_lengths]]

  @doc "Every metric, for `live_dashboard`'s `metrics:`."
  @spec metrics() :: [Telemetry.Metrics.t()]
  def metrics do
    phoenix() ++ vm() ++ repo() ++ Lagrange.Observability.metrics() ++ registered()
  end

  @doc false
  @spec library_events() :: [[atom()]]
  def library_events, do: @phoenix_events ++ @vm_events ++ Catalog.external()

  defp phoenix do
    [
      summary("phoenix.endpoint.start.system_time", unit: @native_ms),
      summary("phoenix.endpoint.stop.duration", unit: @native_ms),
      summary("phoenix.router_dispatch.start.system_time", tags: [:route], unit: @native_ms),
      summary("phoenix.router_dispatch.exception.duration", tags: [:route], unit: @native_ms),
      summary("phoenix.router_dispatch.stop.duration", tags: [:route], unit: @native_ms),
      summary("phoenix.socket_connected.duration", unit: @native_ms),
      sum("phoenix.socket_drain.count"),
      summary("phoenix.channel_joined.duration", unit: @native_ms),
      summary("phoenix.channel_handled_in.duration", tags: [:event], unit: @native_ms)
    ]
  end

  defp vm do
    [
      summary("vm.memory.total", unit: {:byte, :kilobyte}),
      summary("vm.total_run_queue_lengths.total"),
      summary("vm.total_run_queue_lengths.cpu"),
      summary("vm.total_run_queue_lengths.io")
    ]
  end

  defp repo do
    for query <- Catalog.external(),
        {measure, description} <- [
          total_time: "The sum of the other measurements",
          decode_time: "The time spent decoding the data received from the database",
          query_time: "The time spent executing the query",
          queue_time: "The time spent waiting for a database connection",
          idle_time:
            "The time the connection spent waiting before being checked out for the query"
        ] do
      summary(Enum.join(query ++ [measure], "."), unit: @native_ms, description: description)
    end
  end

  defp registered do
    for module <- Catalog.modules(),
        function_exported?(module, :metrics, 0),
        metric <- module.metrics(),
        do: metric
  end
end
