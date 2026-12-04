defmodule Lagrange.Observability.Kernel do
  @moduledoc "The observability processes every product runs and never registers (`platform/FR-072`)."
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def queues, do: [observability: 1]

  @impl Lagrange.Extension
  def crontab,
    do: [
      {"* * * * *", Lagrange.Observability.Workers.SweepNotices},
      {"* * * * *", Lagrange.Observability.Workers.Fold},
      {"17 * * * *", Lagrange.Observability.Workers.Partitions}
    ]

  @impl Lagrange.Extension
  def routes do
    quote do
      forward("/observe/v1", Lagrange.Observability.Ingest)
    end
  end

  @impl Lagrange.Extension
  def operator_commands do
    [
      {"observe.converge", {Lagrange.Observability.Commands, :converge},
       "enrolls the converged hosts as sources, writing new tokens to a directory, and revokes the hosts gone"},
      {"observe.merge", {Lagrange.Observability.Commands, :merge},
       "moves a source's events to another source, skipping those it holds, and revokes it"}
    ]
  end

  # The machine agent's settings (`observability/FR-022`, `observability/FR-024`):
  # `Lagrange.Observability.Agent.main/1` reads them where the agent runs, a
  # release's `eval` or `mix lagrange.observe.agent`, its flags first.
  @impl Lagrange.Extension
  def config_keys do
    [
      {:lagrange_observability, Lagrange.Observability.Agent,
       [
         url: [type: {:or, [:string, nil]}, variable: "LAGRANGE_OBSERVE_URL"],
         token: [type: {:or, [:string, nil]}, variable: "LAGRANGE_OBSERVE_TOKEN"],
         state: [type: {:or, [:string, nil]}, variable: "LAGRANGE_OBSERVE_STATE"]
       ]}
    ]
  end

  @impl Lagrange.Extension
  def children(_options),
    do: [Supervisor.child_spec(Lagrange.Observability.Supervisor, id: :lagrange_observability)]

  # ⚠️ The node's rollup reporter and queue-depth poller are no test's processes:
  # on their timers they read outside every sandbox. A test starts its own.
  @impl Lagrange.Extension
  def suite,
    do: [
      config: [
        {:lagrange_observability, Lagrange.Observability.Supervisor,
         [rollups?: false, queue_depth_ms: nil]}
      ]
    ]
end
