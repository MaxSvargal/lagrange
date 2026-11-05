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
end
