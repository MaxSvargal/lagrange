defmodule Lagrange.Engine.Performance.Roles do
  @moduledoc """
  `Stage.role_performance`: per role and group, p50 and
  p95 of the duration of the stages started in the period, and the retry
  rate -- attempts past the first over the runs that ran the role.

  One `SELECT` per group of the split, grouped by role: its size does not
  grow with the roles. Only the platform admin reaches the action, so the
  read applies no row policy.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  import Ecto.Query, only: [from: 2, exclude: 2, select: 3, subquery: 1]
  require Ash.Query

  alias Lagrange.Engine.Performance
  alias Lagrange.Engine.Role
  alias Lagrange.Engine.Stage

  @impl true
  def run(input, _opts, context) do
    %{from: from, to: to} = input.arguments
    split = Map.get(input.arguments, :split)
    origins = Performance.origins(input.arguments)
    opts = Performance.read_opts(context)

    with {:ok, groups} <- Performance.groups(split, from, to, opts) do
      Performance.each_group(groups, &group(&1, split, {from, to, origins}))
    end
  end

  defp group(key, split, {from, to, origins}) do
    query =
      Stage
      |> Ash.Query.filter(
        started_at >= ^from and started_at < ^to and is_nil(reused_from_stage_id)
      )
      |> Performance.of_origins(:via_run, origins)
      |> Performance.within(:via_run, split, key)

    with {:ok, stages} <- Ash.Query.data_layer_query(query),
         {:ok, figures} <- figures(stages) do
      figures = Map.new(figures, &{&1.role, &1})
      {:ok, Enum.map(Role.values(), &row(&1, figures[&1] || %{}, Performance.label(split, key)))}
    end
  end

  defp figures(stages) do
    stages =
      stages
      |> exclude(:select)
      |> select([s], %{
        role: s.role,
        run_id: s.run_id,
        attempt: s.attempt,
        duration: fragment("extract(epoch from (? - ?)) * 1000", s.finished_at, s.started_at)
      })

    from(s in subquery(stages),
      group_by: s.role,
      select: %{
        role: s.role,
        stages: count(),
        runs: count(s.run_id, :distinct),
        retried: filter(count(), s.attempt > 1)
      }
    )
    |> Performance.select_percentiles([{:p50_ms, 0.5, :duration}, {:p95_ms, 0.95, :duration}])
    |> Performance.all()
  end

  defp row(role, figures, label) do
    Map.merge(label, %{
      role: role,
      stages: figures[:stages] || 0,
      p50_ms: figures[:p50_ms],
      p95_ms: figures[:p95_ms],
      retry_rate: Performance.ratio(figures[:retried], figures[:runs])
    })
  end
end
