defmodule Lagrange.Observability.Kernel do
  @moduledoc "The observability processes every product runs and never registers (`platform/FR-072`)."
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def queues, do: [observability: 1]

  @impl Lagrange.Extension
  def crontab, do: [{"* * * * *", Lagrange.Observability.Workers.SweepNotices}]

  @impl Lagrange.Extension
  def children(_options),
    do: [Supervisor.child_spec(Lagrange.Observability.Supervisor, id: :lagrange_observability)]

  # The node's rollup reporter and queue-depth poller are no test's processes:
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
