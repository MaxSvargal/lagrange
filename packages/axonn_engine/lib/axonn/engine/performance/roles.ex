defmodule Axonn.Engine.Performance.Roles do
  @moduledoc """
  `Stage.role_performance`: per role and group, p50 and
  p95 of the duration of the stages started in the period, and the retry
  rate -- attempts past the first over the runs that ran the role.

  One `Ash.aggregate` per group: each role's figures are aggregates filtered
  on the role, so the database groups them in one `SELECT`.
  """
  use Ash.Resource.Actions.Implementation

  import Ash.Expr, only: [expr: 1]
  require Ash.Query

  alias Axonn.Engine.Performance
  alias Axonn.Engine.Performance.Percentile
  alias Axonn.Engine.Role
  alias Axonn.Engine.Stage

  @impl true
  def run(input, _opts, context) do
    %{from: from, to: to} = input.arguments
    split = Map.get(input.arguments, :split)
    origins = Performance.origins(input.arguments)
    opts = Ash.Context.to_opts(context)

    with {:ok, groups} <- Performance.groups(split, from, to, opts) do
      Performance.each_group(groups, &group(&1, split, {from, to, origins}, opts))
    end
  end

  defp group(key, split, {from, to, origins}, opts) do
    query =
      Stage
      |> Ash.Query.filter(
        started_at >= ^from and started_at < ^to and is_nil(reused_from_stage_id)
      )
      |> Performance.of_origins(:via_run, origins)
      |> Performance.within(:via_run, split, key)

    with {:ok, figures} <- Ash.aggregate(query, aggregates(), opts) do
      {:ok, Enum.map(Role.values(), &row(&1, figures, Performance.label(split, key)))}
    end
  end

  defp aggregates do
    Enum.flat_map(Role.values(), fn role ->
      on_role = [filter: expr(role == ^role)]

      [
        {name(role, :stages), :count, query: on_role},
        {name(role, :runs), :count, field: :run_id, uniq?: true, query: on_role},
        {name(role, :retried), :count, query: [filter: expr(role == ^role and attempt > 1)]},
        {name(role, :p50), :custom, percentile(0.5, on_role)},
        {name(role, :p95), :custom, percentile(0.95, on_role)}
      ]
    end)
  end

  defp percentile(p, on_role),
    do: [type: :float, implementation: {Percentile, p: p}, query: on_role]

  defp row(role, figures, label) do
    runs = figures[name(role, :runs)]

    Map.merge(label, %{
      role: role,
      stages: figures[name(role, :stages)] || 0,
      p50_ms: figures[name(role, :p50)],
      p95_ms: figures[name(role, :p95)],
      retry_rate: Performance.ratio(figures[name(role, :retried)], runs)
    })
  end

  # The aggregate names: roles are a closed set, so these atoms are too.
  defp name(role, figure) when figure in [:stages, :runs, :retried, :p50, :p95],
    do: :"#{role}_#{figure}"
end
