defmodule Axonn.Engine.Performance.Stages do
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
  `engine_stages.started_at` (indexed): each stage's account summed from its
  invocations, a replayed call left out (`agents/FR-436`), walls from `RunWall` and tool calls from the counts each stage
  recorded with its account (`StageToolCount`), with no join to consumption. A figure of an empty
  group is `nil`, never `0`.

  A stage with no manifest (recorded before manifests existed) counts toward
  its role, and under the split it groups under digest `nil`, "no
  configuration". The split never applies to run figures.
  """
  use Ash.Resource.Actions.Implementation

  import Ash.Expr, only: [expr: 1]
  require Ash.Query

  alias Axonn.Engine.Invocation
  alias Axonn.Engine.Performance
  alias Axonn.Engine.Performance.Percentile
  alias Axonn.Engine.Pipelines
  alias Axonn.Engine.Role
  alias Axonn.Engine.Stage
  alias Axonn.Engine.RunWall
  alias Axonn.Engine.StageToolCount

  @tokens ~w(input_tokens output_tokens cache_read_tokens cache_write_tokens)a
  @medians [:cost_usd, :turns, :tool_calls]
  @tools_shown 5

  @impl true
  def run(input, _opts, context) do
    %{from: from, to: to} = input.arguments
    split = Map.get(input.arguments, :split)
    opts = Ash.Context.to_opts(context)
    pipeline = Pipelines.name(input.arguments[:pipeline])

    period = %{
      from: from,
      to: to,
      origins: Performance.origins(input.arguments),
      pipeline: pipeline,
      roles: Enum.filter(Role.values(), &Pipelines.declares?(pipeline, :role, &1))
    }

    with {:ok, groups} <- groups(split, period, opts),
         {:ok, codes} <- codes(period, opts),
         {:ok, tools} <- tool_names(period, opts),
         {:ok, rows} <-
           Performance.each_group(groups, &group(&1, split, period, codes, tools, opts)) do
      {:ok, rows ++ empty_roles(split, rows, period.roles)}
    end
  end

  @summary_days 7
  @summed ~w(input_tokens output_tokens cache_read_tokens cache_write_tokens cost_usd)a

  @doc """
  Per role, the summed account of the stages started in `[from, to)`
  (default the last #{@summary_days} days), read from their invocations: a
  replayed call spent nothing and is left out (`agents/FR-436`). Takes
  `roles:` (default every role), `from:`, `to:` and the read's options.
  """
  @spec summary(keyword()) :: [map()]
  def summary(opts) do
    {roles, opts} = Keyword.pop_lazy(opts, :roles, &Role.values/0)
    {to, opts} = Keyword.pop_lazy(opts, :to, &Axonn.Engine.Clock.now/0)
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

  # The digests of the stages started in the period: a handful of rows, one
  # per configuration the period ran.
  defp groups(nil, _period, _opts), do: {:ok, [:all]}

  defp groups(:manifest, period, opts) do
    period
    |> stages()
    |> Ash.Query.distinct(:manifest_digest)
    |> Ash.Query.select([:manifest_digest])
    |> Ash.read(opts)
    |> case do
      {:ok, rows} -> {:ok, rows |> Enum.map(& &1.manifest_digest) |> Enum.sort()}
      error -> error
    end
  end

  # The wall codes met by the period's stages; bounded by the code table.
  defp codes(period, opts) do
    period
    |> walls()
    |> Ash.Query.distinct(:code)
    |> Ash.Query.select([:code])
    |> Ash.read(opts)
    |> case do
      {:ok, rows} -> {:ok, rows |> Enum.map(& &1.code) |> Enum.sort()}
      error -> error
    end
  end

  # The tool names the period's stages called; bounded by the tools a role
  # is granted, so one row per name.
  defp tool_names(period, opts) do
    period
    |> tool_counts()
    |> Ash.Query.distinct(:tool)
    |> Ash.Query.select([:tool])
    |> Ash.read(opts)
    |> case do
      {:ok, rows} -> {:ok, rows |> Enum.map(& &1.tool) |> Enum.sort()}
      error -> error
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

  defp group(digest, split, period, codes, tools, opts) do
    with {:ok, stage_figures} <-
           Ash.aggregate(within(stages(period), digest), stage_aggregates(), opts),
         {:ok, wall_figures} <- wall_figures(digest, period, codes, opts),
         {:ok, tool_figures} <- tool_figures(digest, period, tools, opts) do
      figures = Map.merge(stage_figures, Map.merge(wall_figures, tool_figures))

      rows =
        for role <- period.roles,
            split == nil or (figures[name(role, :stages)] || 0) > 0 do
          row(role, figures, codes, tools, label(split, digest))
        end

      {:ok, rows}
    end
  end

  defp within(query, :all), do: query
  defp within(query, nil), do: Ash.Query.filter(query, is_nil(manifest_digest))
  defp within(query, digest), do: Ash.Query.filter(query, manifest_digest == ^digest)

  defp stage_aggregates do
    Enum.flat_map(Role.values(), fn role ->
      on_role = [filter: expr(role == ^role)]

      [
        {name(role, :stages), :count, query: on_role},
        {name(role, :completed), :count,
         query: [filter: expr(role == ^role and not is_nil(finished_at))]},
        {name(role, :p50_ms), :custom, percentile(0.5, :duration, on_role)},
        {name(role, :p95_ms), :custom, percentile(0.95, :duration, on_role)}
      ] ++
        Enum.flat_map(@tokens, fn kind ->
          [
            {name(role, :"p50_#{kind}"), :custom, percentile(0.5, {:invoked, kind}, on_role)},
            {name(role, :"p95_#{kind}"), :custom, percentile(0.95, {:invoked, kind}, on_role)}
          ]
        end) ++
        Enum.map(
          @medians,
          &{name(role, :"p50_#{&1}"), :custom, percentile(0.5, {:invoked, &1}, on_role)}
        )
    end)
  end

  defp percentile(p, of, on_role),
    do: [type: :float, implementation: {Percentile, p: p, of: of}, query: on_role]

  defp wall_figures(digest, period, codes, opts) do
    in_period = period |> walls() |> stage_within(digest)

    aggregates =
      Enum.flat_map(Role.values(), fn role ->
        [
          {name(role, :walled), :count,
           field: :stage_id, uniq?: true, query: [filter: expr(stage.role == ^role)]}
          | for code <- codes do
              {wall_name(role, code), :count,
               query: [filter: expr(stage.role == ^role and code == ^code)]}
            end
        ]
      end)

    Ash.aggregate(in_period, aggregates, opts)
  end

  defp stage_within(query, :all), do: query
  defp stage_within(query, nil), do: Ash.Query.filter(query, is_nil(stage.manifest_digest))

  defp stage_within(query, digest),
    do: Ash.Query.filter(query, stage.manifest_digest == ^digest)

  defp tool_figures(_digest, _period, [], _opts), do: {:ok, %{}}

  defp tool_figures(digest, period, tools, opts) do
    in_period = period |> tool_counts() |> stage_within(digest)

    aggregates =
      for role <- Role.values(), {tool, index} <- Enum.with_index(tools) do
        {tool_name(role, index), :sum,
         field: :calls, query: [filter: expr(stage.role == ^role and tool == ^tool)]}
      end

    Ash.aggregate(in_period, aggregates, opts)
  end

  defp row(role, figures, codes, tools, label) do
    stages = figures[name(role, :stages)] || 0
    walled = figures[name(role, :walled)] || 0

    medians =
      Map.new(
        [:p50_ms, :p95_ms] ++
          Enum.flat_map(@tokens, &[:"p50_#{&1}", :"p95_#{&1}"]) ++
          Enum.map(@medians, &:"p50_#{&1}"),
        &{&1, figures[name(role, &1)]}
      )

    walls =
      for code <- codes,
          (figures[wall_name(role, code)] || 0) > 0,
          into: %{},
          do: {code, figures[wall_name(role, code)]}

    # The period's tool names, a bounded handful: ranked here, after the
    # database counted them.
    top =
      tools
      |> Enum.with_index()
      |> Enum.map(fn {tool, index} ->
        %{name: tool, calls: figures[tool_name(role, index)] || 0}
      end)
      |> Enum.filter(&(&1.calls > 0))
      |> Enum.sort_by(&{-&1.calls, &1.name})
      |> Enum.take(@tools_shown)

    label
    |> Map.merge(medians)
    |> Map.merge(%{
      role: role,
      stages: stages,
      completed: figures[name(role, :completed)] || 0,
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
      row(role, %{}, [], [], %{manifest_digest: nil})
    end
  end

  # The aggregate names. Roles, figures and wall codes are closed sets of
  # atoms; a tool name is free text, so it is named by its index instead.
  defp name(role, figure), do: :"#{role}__#{figure}"
  defp wall_name(role, code), do: :"#{role}__wall__#{code}"
  defp tool_name(role, index), do: :"#{role}__tool__#{index}"
end
