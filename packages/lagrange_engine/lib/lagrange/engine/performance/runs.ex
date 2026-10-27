defmodule Lagrange.Engine.Performance.Runs do
  @moduledoc """
  `Run.performance`: per group, the runs created in the
  period, how many completed, the count of each terminal cause, who decided
  the runs' routes (`admin-console/FR-031`), tokens and cost per completed
  run, and failed chat turns.

  Three queries per group: the run counts share one `SELECT`; tokens and cost
  join the completed runs' consumption records; failed turns count messages.
  A failed chat turn is an `:undelivered` message.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  import Ash.Expr, only: [expr: 1]
  require Ash.Query

  alias Lagrange.Engine.Ids
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Message
  alias Lagrange.Engine.Performance
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Routes
  alias Lagrange.Engine.TerminalCause

  @consumption Lagrange.Engine.Meter.consumption()

  @impl true
  def run(input, _opts, context) do
    {from, to} = Performance.period(input.arguments[:from], input.arguments[:to])
    split = Map.get(input.arguments, :split)
    origins = Performance.origins(input.arguments)
    pipeline = Pipelines.name(input.arguments[:pipeline])
    opts = Performance.read_opts(context)

    with {:ok, groups} <- groups(split, pipeline, from, to, opts) do
      Performance.each_group(
        groups,
        &group(&1, split, %{from: from, to: to, origins: origins, pipeline: pipeline}, opts)
      )
    end
  end

  defp groups(:stage, pipeline, _from, _to, _opts), do: {:ok, Pipeline.role_names(pipeline)}
  defp groups(split, _pipeline, from, to, opts), do: Performance.groups(split, from, to, opts)

  defp group(key, split, %{from: from, to: to, origins: origins, pipeline: pipeline}, opts) do
    runs =
      Run
      |> Performance.created_within(from, to)
      |> Performance.of_origins(:run, origins)
      |> Performance.of_pipeline(:run, pipeline)
      |> Performance.within(:run, split, key)

    with {:ok, counts} <- Ash.aggregate(runs, count_aggregates(), opts),
         {:ok, spent} <- spent(split, key, {from, to, origins, pipeline}, opts),
         {:ok, failed_turns} <- failed_turns(split, key, {from, to, origins, pipeline}, opts) do
      completed = counts.completed

      {:ok,
       [
         Map.merge(Performance.label(split, key), %{
           runs: counts.runs,
           completed: completed,
           success_rate: Performance.ratio(completed, counts.runs),
           causes: causes(counts),
           deciders: Map.new(Routes.deciders(), &{&1, counts[decider_name(&1)]}),
           tokens_per_completed: Performance.ratio(spent.tokens, completed),
           cost_per_completed: Performance.ratio(spent.cost, completed),
           failed_turns: failed_turns
         })
       ]}
    end
  end

  defp count_aggregates do
    [
      {:runs, :count, []},
      {:completed, :count, query: [filter: expr(state == :completed)]}
      | for cause <- TerminalCause.values() do
          {cause_name(cause), :count, query: [filter: expr(terminal_cause == ^cause)]}
        end
    ] ++
      for decider <- Routes.deciders() do
        {decider_name(decider), :count, query: [filter: expr(route_decided_by == ^decider)]}
      end
  end

  # Only the causes that happened: a breakdown of forty zeros is noise.
  defp causes(counts) do
    for cause <- TerminalCause.values(),
        (count = counts[cause_name(cause)]) > 0,
        into: %{},
        do: {cause, count}
  end

  # Tokens and cost of the group's completed runs, summed over their
  # consumption records. Metering names a run by an opaque `run_ref` string,
  # so the join is the `exists`. In a model group, only that model's records.
  defp spent(split, key, {from, to, origins, pipeline}, opts) do
    token_units = Lagrange.Engine.Meter.token_units()
    low = Ids.floor(from)
    high = Ids.floor(to)

    run =
      expr(
        type(id, :string) == parent(run_ref) and state == :completed and
          id >= ^low and id < ^high and origin in ^origins and
          pipeline == ^pipeline and ^run_in_group(split, key)
      )

    @consumption
    |> Ash.Query.filter(exists(Run, ^run))
    |> record_in_group(split, key)
    |> Ash.aggregate(
      [
        {:tokens, :sum, field: :quantity, query: [filter: expr(unit in ^token_units)]},
        {:cost, :sum, field: :amount}
      ],
      opts
    )
  end

  defp run_in_group(:kind, kind), do: expr(kind == ^kind)

  defp run_in_group(:render, nil),
    do: expr(is_nil(fragment("(? ->> 'render')", settled_brief_content)))

  defp run_in_group(:render, render) do
    render = to_string(render)
    expr(fragment("(? ->> 'render')", settled_brief_content) == ^render)
  end

  defp run_in_group(:item, item),
    do:
      expr(
        fragment("coalesce(jsonb_exists(? -> 'items', ?), false)", settled_brief_content, ^item)
      )

  defp run_in_group(:route, route), do: expr(route == ^route)
  defp run_in_group(:arm, arm), do: expr(experiment_arm_id == ^arm)
  defp run_in_group(:stage, role), do: expr(exists(stages, role == ^role))
  defp run_in_group(_split, _key), do: true

  defp record_in_group(query, :model, model), do: Ash.Query.filter(query, model_ref == ^model)
  defp record_in_group(query, _split, _key), do: query

  defp failed_turns(split, key, {from, to, origins, pipeline}, opts) do
    Message
    |> Ash.Query.filter(fate == :undelivered and inserted_at >= ^from and inserted_at < ^to)
    |> Performance.of_origins(:via_run, origins)
    |> Performance.of_pipeline(:via_run, pipeline)
    |> Performance.within(:via_run, split, key)
    |> Ash.count(opts)
  end

  defp cause_name(cause), do: :"cause_#{cause}"

  for decider <- Routes.deciders() do
    defp decider_name(unquote(decider)), do: unquote(:"decided_by_#{decider}")
  end
end
