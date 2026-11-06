defmodule Lagrange.Hosting.Routing.EdgePush do
  @moduledoc """
  Puts one environment's routes on the edge now, instead of at the
  reconciler's next pass.

  This is a request for a pass, not a write of its own: the route set is
  written whole, one pass at a time, by `Lagrange.Hosting.Routing.CaddyReconciler`.
  A push asks for a pass, which starts at once or right after the pass
  in flight, and reads the source after the push asked. A write of its
  own here would race that pass: one that read the source before this
  change would write the old address back over it.

  Callers: `Lagrange.Hosting.BootRecovery`, after it marks a lost sandbox
  `starting` (that pass withdraws the route to the dead port), and
  `Lagrange.Hosting.Workers.ColdStartWorker`, after every start, whether it
  worked or not -- a start that worked moves the sandbox to a new port,
  and the edge must dial it at once. `Lagrange.Hosting.Routing.Changes.PushCrawlerFile`
  asks the same way, directly.

  A push fails nothing: it is a cast that neither waits nor raises, and
  it is `:ok` on a host that runs no reconciler. The reconciler's timer
  converges the edge without it; what this saves is the interval, which
  after a restart is an outage.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Routing.CaddyReconciler

  @doc """
  Asks for a pass that carries `environment_id`'s routes. Always `:ok`.

  Emits `[:lagrange, :routing, :edge, :pushed]` with `%{requested: 1}` when the
  edge is on (`0` when off), and `%{environment_id:, enabled?:}` as metadata.
  """
  @spec push(Ecto.UUID.t() | String.t(), keyword()) :: :ok
  def push(environment_id, opts \\ []) do
    enabled? = enabled?()
    if enabled?, do: CaddyReconciler.request(Keyword.get(opts, :server, CaddyReconciler))

    :telemetry.execute(
      [:lagrange, :routing, :edge, :pushed],
      %{requested: if(enabled?, do: 1, else: 0)},
      %{environment_id: environment_id, enabled?: enabled?}
    )

    :ok
  end

  @doc "Whether the edge is on in this deployment."
  @spec enabled?() :: boolean()
  def enabled? do
    :lagrange_hosting
    |> Lagrange.Config.get_env(CaddyReconciler, [])
    |> Keyword.get(:enabled, false)
    |> Kernel.==(true)
  end
end
