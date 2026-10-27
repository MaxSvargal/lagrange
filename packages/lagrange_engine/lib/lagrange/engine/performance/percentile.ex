defmodule Lagrange.Engine.Performance.Percentile do
  @moduledoc """
  A percentile of a span over a group's rows, as an aggregate.

  `percentile_cont` interpolates between the two middle rows, as a median
  does. A row whose span is `NULL` (a run still going has no
  `terminated_at`) is skipped by the ordered-set aggregate. No row at all
  reads `NULL`, never zero.

  Options:

    * `:p` -- the fraction, such as `0.5` or `0.95`.
    * `:of` -- `{:span, from, to}`, the milliseconds between two timestamps
      of the row (a run's `started_at` and `terminated_at`).
  """
  @moduledoc tier: :internal
  use AshPostgres.CustomAggregate

  require Ecto.Query

  @impl true
  def dynamic(opts, binding) do
    p = Keyword.fetch!(opts, :p)
    {:span, from, to} = Keyword.fetch!(opts, :of)

    Ecto.Query.dynamic(
      [],
      fragment(
        "percentile_cont(?::float8) WITHIN GROUP (ORDER BY extract(epoch from (? - ?)) * 1000)",
        ^p,
        field(as(^binding), ^to),
        field(as(^binding), ^from)
      )
    )
  end
end
