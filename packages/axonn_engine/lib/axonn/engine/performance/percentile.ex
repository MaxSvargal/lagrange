defmodule Axonn.Engine.Performance.Percentile do
  @moduledoc """
  A percentile of an expression over a group's rows, as an aggregate.

  `percentile_cont` interpolates between the two middle rows, as a median
  does. A row whose expression is `NULL` (a stage still running has no
  `finished_at`; a stage with no account has no tokens) is skipped by the
  ordered-set aggregate. No row at all reads `NULL`, never zero.

  Options:

    * `:p` -- the fraction, such as `0.5` or `0.95`.
    * `:of` -- what is ordered: `:duration` (the default), a stage's
      duration in milliseconds from `started_at` to `finished_at`,
      `{:span, from, to}`, the milliseconds between two other timestamps
      (a run's `started_at` and `terminated_at`), a numeric attribute of
      the row, or `{:invoked, figure}`, a stage's `figure` summed over its
      invocations, a replayed call left out (`agents/FR-436`).
  """
  use AshPostgres.CustomAggregate

  require Ecto.Query

  @impl true
  def dynamic(opts, binding) do
    p = Keyword.fetch!(opts, :p)

    case Keyword.get(opts, :of, :duration) do
      :duration ->
        span(p, binding, :started_at, :finished_at)

      {:span, from, to} ->
        span(p, binding, from, to)

      {:invoked, figure} ->
        invoked(p, binding, figure)

      field when is_atom(field) ->
        Ecto.Query.dynamic(
          [],
          fragment(
            "percentile_cont(?::float8) WITHIN GROUP (ORDER BY ?::float8)",
            ^p,
            field(as(^binding), ^field)
          )
        )
    end
  end

  for figure <-
        ~w(input_tokens output_tokens cache_read_tokens cache_write_tokens cost_usd turns tool_calls duration_ms)a do
    @sql "percentile_cont(?::float8) WITHIN GROUP (ORDER BY (SELECT sum(i.#{figure}) " <>
           "FROM engine_invocations AS i WHERE i.stage_id = ? AND i.origin <> 'replayed')::float8)"

    defp invoked(p, binding, unquote(figure)) do
      Ecto.Query.dynamic([], fragment(@sql, ^p, field(as(^binding), :id)))
    end
  end

  defp span(p, binding, from, to) do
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
