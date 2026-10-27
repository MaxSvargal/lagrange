defmodule Lagrange.Engine.Performance.Stages do
  @moduledoc """
  `Stage.stage_performance` (`agents/FR-292`): per role, and per manifest
  digest within a role when the split is `:manifest`, the figures of the
  stages started in `[from, to)`:

    * `stages` and `completed` (finished) stage counts;
    * p50 and p95 of a completed stage's duration (`p50_ms`, `p95_ms`);
    * p50 and p95 tokens per stage, by kind (`p50_input_tokens`, ...);
    * the median cost, turns and tool calls per stage;
    * `walled_stages`, the distinct stages with at least one wall, and
      `wall_rate`, their share of `stages`; `walls`, the count per code;
    * `tools`, the tools most called, as `%{name:, calls:}`.

  Everything is computed in the database, filtered on
  `engine_stages.started_at` (indexed), in statements grouped by role (and
  digest): each stage's account summed from its invocations once, a replayed
  call left out (`engine/FR-436`), walls from `RunWall` and tool calls from
  the counts each stage recorded with its account (`StageToolCount`), with no
  join to consumption. A figure of an empty group is `nil`, never `0`. Only
  the platform admin reaches the action, so the reads apply no row policy.

  A stage with no manifest (recorded before manifests existed) counts toward
  its role, and under the split it groups under digest `nil`, "no
  configuration". The split never applies to run figures.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  import Ash.Expr, only: [expr: 1]

  import Ecto.Query,
    only: [from: 2, exclude: 2, group_by: 3, select: 3, select_merge: 3, subquery: 1]

  require Ash.Query

  alias Lagrange.Engine.Invocation
  alias Lagrange.Engine.Performance
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Role
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.RunWall
  alias Lagrange.Engine.StageToolCount

  @tokens ~w(input_tokens output_tokens cache_read_tokens cache_write_tokens)a
  @medians [:cost_usd, :turns, :tool_calls]
  @tools_shown 5
  @summed_figures @tokens ++ @medians
  @percentiles [{:p50_ms, 0.5, :duration}, {:p95_ms, 0.95, :duration}] ++
                 Enum.flat_map(@tokens, &[{:"p50_#{&1}", 0.5, &1}, {:"p95_#{&1}", 0.95, &1}]) ++
                 Enum.map(@medians, &{:"p50_#{&1}", 0.5, &1})

  @impl true
  def run(input, _opts, _context) do
    %{from: from, to: to} = input.arguments
    split = Map.get(input.arguments, :split)
    pipeline = Pipelines.name(input.arguments[:pipeline])

    period = %{
      from: from,
      to: to,
      origins: Performance.origins(input.arguments),
      pipeline: pipeline,
      roles: Enum.filter(Role.values(), &Pipelines.declares?(pipeline, :role, &1))
    }

    with {:ok, stages} <- stage_figures(period, split),
         {:ok, walled} <- walled(period, split),
         {:ok, walls} <- wall_counts(period, split),
         {:ok, tools} <- tool_calls(period, split) do
      rows = rows(split, period.roles, stages, walled, walls, tools)
      {:ok, rows ++ empty_roles(split, rows, period.roles)}
    end
  end

  @summary_days 7
  @summed ~w(input_tokens output_tokens cache_read_tokens cache_write_tokens cost_usd)a

  @doc """
  Per role, the summed account of the stages started in `[from, to)`
  (default the last #{@summary_days} days), read from their invocations: a
  replayed call spent nothing and is left out (`engine/FR-436`). Takes
  `roles:` (default every role), `from:`, `to:` and the read's options.
  """
  @spec summary(keyword()) :: [map()]
  def summary(opts) do
    {roles, opts} = Keyword.pop_lazy(opts, :roles, &Role.values/0)
    {to, opts} = Keyword.pop_lazy(opts, :to, &Lagrange.Engine.Clock.now/0)
    {from, opts} = Keyword.pop_lazy(opts, :from, fn -> DateTime.add(to, -@summary_days, :day) end)

    aggregates =
      Enum.flat_map(roles, fn role ->
        on_role = [filter: expr(stage.role == ^role)]

        [{name(role, :stages), :count, field: :stage_id, uniq?: true, query: on_role}] ++
          Enum.map(@summed, &{name(role, &1), :sum, field: &1, query: on_role})
      end)

    figures =
      Invocation
      |> Ash.Query.filter(
        origin != :replayed and stage.started_at >= ^from and stage.started_at < ^to and
          is_nil(stage.reused_from_stage_id)
      )
      |> Ash.aggregate!(aggregates, opts)

    for role <- roles do
      Map.new([:stages | @summed], &{&1, figures[name(role, &1)]})
      |> Map.update!(:stages, &(&1 || 0))
      |> Map.put(:role, role)
    end
  end

  defp stages(period) do
    Stage
    |> Ash.Query.filter(
      started_at >= ^period.from and started_at < ^period.to and is_nil(reused_from_stage_id)
    )
    |> Performance.of_origins(:via_run, period.origins)
    |> Performance.of_pipeline(:via_run, period.pipeline)
  end

  defp walls(period) do
    RunWall
    |> Ash.Query.filter(
      stage.started_at >= ^period.from and stage.started_at < ^period.to and
        is_nil(stage.reused_from_stage_id)
    )
    |> Performance.of_origins(:via_run, period.origins)
  end

  defp tool_counts(period) do
    StageToolCount
    |> Ash.Query.filter(
      stage.started_at >= ^period.from and stage.started_at < ^period.to and
        is_nil(stage.reused_from_stage_id)
    )
    |> Performance.of_origins(:via_run, period.origins)
  end

  # Each stage's account summed from its invocations once, by one join, then
  # the percentiles over each role (and digest): the statement's size does
  # not grow with the roles, figures, wall codes or tools.
  defp stage_figures(period, split) do
    with {:ok, stages} <- Ash.Query.data_layer_query(stages(period)) do
      stages =
        stages
        |> exclude(:select)
        |> select([s], %{
          id: s.id,
          role: s.role,
          manifest_digest: s.manifest_digest,
          started_at: s.started_at,
          finished_at: s.finished_at
        })

      per_stage =
        Enum.reduce(
          @summed_figures,
          from(s in subquery(stages),
            left_join: i in "engine_invocations",
            on: i.stage_id == s.id and i.origin != "replayed",
            group_by: [s.id, s.role, s.manifest_digest, s.started_at, s.finished_at],
            select: %{
              role: s.role,
              manifest_digest: s.manifest_digest,
              finished: not is_nil(s.finished_at),
              duration:
                fragment("extract(epoch from (? - ?)) * 1000", s.finished_at, s.started_at)
            }
          ),
          &select_merge(&2, [_s, i], %{^&1 => sum(field(i, ^&1))})
        )

      from(f in subquery(per_stage),
        group_by: f.role,
        select: %{role: f.role, stages: count(), completed: filter(count(), f.finished)}
      )
      |> Performance.select_percentiles(@percentiles)
      |> by_digest(split)
      |> Performance.all()
    end
  end

  defp by_digest(query, nil), do: query

  defp by_digest(query, :manifest) do
    query
    |> group_by([f], f.manifest_digest)
    |> select_merge([f], %{manifest_digest: f.manifest_digest})
  end

  defp walled(period, split) do
    on_stage(walls(period), [:stage_id], split, fn query ->
      select(query, [w, s], %{role: s.role, walled: count(w.stage_id, :distinct)})
    end)
  end

  defp wall_counts(period, split) do
    on_stage(walls(period), [:stage_id, :code], split, fn query ->
      query
      |> group_by([w], w.code)
      |> select([w, s], %{role: s.role, code: w.code, count: count()})
    end)
  end

  defp tool_calls(period, split) do
    on_stage(tool_counts(period), [:stage_id, :tool, :calls], split, fn query ->
      query
      |> group_by([t], t.tool)
      |> select([t, s], %{role: s.role, tool: t.tool, calls: type(sum(t.calls), :integer)})
    end)
  end

  # The period's rows of a stage's child, grouped by the stage's role (and
  # digest under the split).
  defp on_stage(query, fields, split, figures) do
    with {:ok, rows} <- Ash.Query.data_layer_query(query) do
      from(r in subquery(rows |> exclude(:select) |> select([r], map(r, ^fields))),
        join: s in Stage,
        on: s.id == r.stage_id,
        group_by: s.role
      )
      |> figures.()
      |> stage_digest(split)
      |> Performance.all()
    end
  end

  defp stage_digest(query, nil), do: query

  defp stage_digest(query, :manifest) do
    query
    |> group_by([_r, s], s.manifest_digest)
    |> select_merge([_r, s], %{manifest_digest: s.manifest_digest})
  end

  defp rows(split, roles, stages, walled, walls, tools) do
    stages = Map.new(stages, &{key(&1), &1})
    walled = Map.new(walled, &{key(&1), &1.walled})
    walls = Enum.group_by(walls, &key/1, &{&1.code, &1.count})
    tools = Enum.group_by(tools, &key/1, &%{name: &1.tool, calls: &1.calls})

    for {role, digest} = key <- keys(split, roles, stages) do
      row(
        role,
        Map.get(stages, key, %{}),
        Map.get(walled, key, 0),
        Map.new(Map.get(walls, key, [])),
        Map.get(tools, key, []),
        label(split, digest)
      )
    end
  end

  defp key(row), do: {row.role, row[:manifest_digest]}

  # Every declared role without the split; under it, each role and digest
  # the period's stages ran, by digest.
  defp keys(nil, roles, _stages), do: Enum.map(roles, &{&1, nil})

  defp keys(:manifest, roles, stages) do
    order = roles |> Enum.with_index() |> Map.new()

    stages
    |> Map.keys()
    |> Enum.filter(fn {role, _digest} -> Map.has_key?(order, role) end)
    |> Enum.sort_by(fn {role, digest} -> {digest, order[role]} end)
  end

  defp row(role, figures, walled, walls, tools, label) do
    stages = figures[:stages] || 0

    top =
      tools
      |> Enum.filter(&(&1.calls > 0))
      |> Enum.sort_by(&{-&1.calls, &1.name})
      |> Enum.take(@tools_shown)

    label
    |> Map.merge(Map.new(@percentiles, fn {figure, _p, _of} -> {figure, figures[figure]} end))
    |> Map.merge(%{
      role: role,
      stages: stages,
      completed: figures[:completed] || 0,
      walled_stages: walled,
      wall_rate: Performance.ratio(walled, stages),
      walls: walls,
      tools: top
    })
  end

  defp label(nil, _digest), do: %{}
  defp label(:manifest, digest), do: %{manifest_digest: digest}

  # Under the split, a role with no stage in the period still reads as one
  # row of no data, under no configuration.
  defp empty_roles(nil, _rows, _roles), do: []

  defp empty_roles(:manifest, rows, roles) do
    present = MapSet.new(rows, & &1.role)

    for role <- roles, not MapSet.member?(present, role) do
      row(role, %{}, 0, %{}, [], %{manifest_digest: nil})
    end
  end

  defp name(role, figure), do: :"#{role}__#{figure}"
end
