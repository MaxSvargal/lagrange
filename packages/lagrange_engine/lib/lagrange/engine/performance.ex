defmodule Lagrange.Engine.Performance do
  @moduledoc """
  Agent performance: figures computed in the database from
  the records runs already keep, over a period, split by run kind, render,
  catalog item, model, route or experiment arm. Replay runs count only when asked for.

  Two generic actions read it: `Run.performance`
  (`Lagrange.Engine.Performance.Runs`) and `Stage.role_performance`
  (`Lagrange.Engine.Performance.Roles`). Each group of the split is one
  `Ash.aggregate` call whose aggregates share a single `SELECT`; nothing loads
  the rows themselves.

  A group with no rows reads as `nil`, never `0.0`: an empty period is "no
  data", and a 0% success rate is a claim.

  A run counts once under each item it includes, so the item groups'
  runs add up to more than the period's.

  ⚠️ The model split is by run. Metering keeps a run as a `run_ref`, not a
  stage, so a run that called two models counts in both groups.
  """
  @moduledoc tier: :internal
  import Ash.Expr, only: [expr: 1]
  require Ash.Query
  require Ash.Sort
  require Ecto.Query

  alias Lagrange.Engine.Ids
  alias Lagrange.Engine.Run

  @consumption Lagrange.Engine.Meter.consumption()

  @splits [:kind, :render, :item, :model, :route, :arm, :stage]

  @typedoc "What the figures are grouped by; `nil` is one overall group."
  @type split :: :kind | :render | :item | :model | :route | :arm | :stage | nil

  @doc false
  @spec splits() :: [atom()]
  def splits, do: @splits

  @doc "Narrows a run query to the runs created in `[from, to)`, as an id range."
  @spec created_within(Ash.Query.t() | module(), DateTime.t(), DateTime.t()) :: Ash.Query.t()
  def created_within(query, from, to) do
    low = Ids.floor(from)
    high = Ids.floor(to)
    Ash.Query.filter(query, id >= ^low and id < ^high)
  end

  @doc """
  The groups of `split` in `[from, to)`. `nil` is the one overall group; a
  kind is every declared kind and a route every route; a render, item, model
  or arm is each one the period used, runs on no arm excluded.
  """
  @spec groups(split(), DateTime.t(), DateTime.t(), keyword()) ::
          {:ok, [term()]} | {:error, term()}
  def groups(nil, _from, _to, _opts), do: {:ok, [nil]}
  def groups(:kind, _from, _to, _opts), do: {:ok, Lagrange.Engine.Run.Kind.kinds()}
  def groups(:route, _from, _to, _opts), do: {:ok, Lagrange.Engine.Routes.names()}

  def groups(:arm, from, to, opts) do
    Run
    |> created_within(from, to)
    |> Ash.Query.filter(not is_nil(experiment_arm_id))
    |> Ash.Query.distinct(:experiment_arm_id)
    |> Ash.Query.select([:experiment_arm_id])
    |> Ash.read(opts)
    |> keys(:experiment_arm_id)
  end

  def groups(:render, from, to, opts) do
    Run
    |> created_within(from, to)
    |> Ash.Query.distinct([
      {Ash.Sort.expr_sort(fragment("(? ->> 'render')", settled_brief_content), :string), :asc}
    ])
    |> Ash.Query.select([:id])
    |> Ash.Query.calculate(
      :key,
      :string,
      expr(fragment("(? ->> 'render')", settled_brief_content))
    )
    |> Ash.read(opts)
    |> case do
      {:ok, rows} -> {:ok, rows |> Enum.map(&render(&1.calculations.key)) |> Enum.sort()}
      error -> error
    end
  end

  def groups(:item, from, to, opts) do
    Run
    |> created_within(from, to)
    |> Ash.Query.distinct([
      {Ash.Sort.expr_sort(fragment("(? -> 'items')::text", settled_brief_content), :string), :asc}
    ])
    |> Ash.Query.select([:id])
    |> Ash.Query.calculate(
      :key,
      :string,
      expr(fragment("(? -> 'items')::text", settled_brief_content))
    )
    |> Ash.read(opts)
    |> case do
      {:ok, rows} ->
        {:ok,
         rows
         |> Enum.flat_map(&items(&1.calculations.key))
         |> Enum.uniq()
         |> Enum.sort()}

      error ->
        error
    end
  end

  def groups(:model, from, to, opts) do
    @consumption
    |> Ash.Query.filter(occurred_at >= ^from and occurred_at < ^to and not is_nil(model_ref))
    |> Ash.Query.distinct(:model_ref)
    |> Ash.Query.select([:model_ref])
    |> Ash.read(opts)
    |> keys(:model_ref)
  end

  @renders %{"plain" => :plain, "live" => :live}

  defp render(key), do: Map.get(@renders, key)

  defp items(nil), do: []

  defp items(json) do
    case Jason.decode(json) do
      {:ok, items} when is_list(items) -> Enum.filter(items, &is_binary/1)
      _not_a_list -> []
    end
  end

  # Distinct keys of a period: a handful of rows, one per arm or model.
  defp keys({:ok, rows}, field),
    do: {:ok, rows |> Enum.map(&Map.fetch!(&1, field)) |> Enum.sort()}

  defp keys(error, _field), do: error

  @doc """
  Narrows `query` to the runs of one group. `at` says where the run is:
  `:run` for a query over runs, `:via_run` for one over rows that belong to a
  run (stages, messages).
  """
  @spec within(Ash.Query.t(), :run | :via_run, split(), term()) :: Ash.Query.t()
  def within(query, _at, nil, _key), do: query

  def within(query, :run, :kind, kind), do: Ash.Query.filter(query, kind == ^kind)

  def within(query, :run, :render, nil),
    do: Ash.Query.filter(query, is_nil(fragment("(? ->> 'render')", settled_brief_content)))

  def within(query, :run, :render, render) do
    render = to_string(render)
    Ash.Query.filter(query, fragment("(? ->> 'render')", settled_brief_content) == ^render)
  end

  def within(query, :run, :item, item) do
    Ash.Query.filter(
      query,
      fragment("coalesce(jsonb_exists(? -> 'items', ?), false)", settled_brief_content, ^item)
    )
  end

  def within(query, :run, :model, model),
    do: Ash.Query.filter(query, exists(consumption, model_ref == ^model))

  def within(query, :run, :route, route), do: Ash.Query.filter(query, route == ^route)
  def within(query, :run, :arm, arm), do: Ash.Query.filter(query, experiment_arm_id == ^arm)

  def within(query, :run, :stage, role),
    do: Ash.Query.filter(query, exists(stages, role == ^role))

  def within(query, :via_run, :kind, kind), do: Ash.Query.filter(query, run.kind == ^kind)

  def within(query, :via_run, :render, nil),
    do: Ash.Query.filter(query, is_nil(fragment("(? ->> 'render')", run.settled_brief_content)))

  def within(query, :via_run, :render, render) do
    render = to_string(render)
    Ash.Query.filter(query, fragment("(? ->> 'render')", run.settled_brief_content) == ^render)
  end

  def within(query, :via_run, :item, item) do
    Ash.Query.filter(
      query,
      fragment("coalesce(jsonb_exists(? -> 'items', ?), false)", run.settled_brief_content, ^item)
    )
  end

  def within(query, :via_run, :model, model),
    do: Ash.Query.filter(query, exists(run.consumption, model_ref == ^model))

  def within(query, :via_run, :route, route), do: Ash.Query.filter(query, run.route == ^route)

  def within(query, :via_run, :arm, arm),
    do: Ash.Query.filter(query, run.experiment_arm_id == ^arm)

  def within(query, :via_run, :stage, role),
    do: Ash.Query.filter(query, exists(run.stages, role == ^role))

  @doc """
  The `[from, to)` a performance action reads: a `nil` bound is open
  (`agents/FR-396`).
  """
  @spec period(DateTime.t() | nil, DateTime.t() | nil) :: {DateTime.t(), DateTime.t()}
  def period(from, to),
    do: {from || ~U[1970-01-01 00:00:00.000000Z], to || ~U[9999-12-31 23:59:59.999999Z]}

  @doc "Narrows `query` to the runs of `pipeline`; `at` is as in `within/4`."
  @spec of_pipeline(Ash.Query.t(), :run | :via_run, atom()) :: Ash.Query.t()
  def of_pipeline(query, :run, pipeline), do: Ash.Query.filter(query, pipeline == ^pipeline)

  def of_pipeline(query, :via_run, pipeline),
    do: Ash.Query.filter(query, run.pipeline == ^pipeline)

  @doc """
  The run origins the figures count: live runs, and replays only when the
  action's `include_replays` argument asks for them (`agents/FR-284`).
  """
  @spec origins(map()) :: [atom()]
  def origins(arguments) do
    if Map.get(arguments, :include_replays, false),
      do: Lagrange.Engine.Routes.origins(),
      else: [:live]
  end

  @doc "Narrows `query` to runs of `origins`; `at` is as in `within/4`."
  @spec of_origins(Ash.Query.t(), :run | :via_run, [atom()]) :: Ash.Query.t()
  def of_origins(query, :run, origins), do: Ash.Query.filter(query, origin in ^origins)
  def of_origins(query, :via_run, origins), do: Ash.Query.filter(query, run.origin in ^origins)

  @doc "How long one performance read may run before it is abandoned."
  @spec timeout() :: pos_integer()
  def timeout, do: :timer.seconds(10)

  @doc "A performance action's read options: its context's, bounded by `timeout/0`."
  @spec read_opts(map()) :: keyword()
  def read_opts(context), do: context |> Ash.Context.to_opts() |> Keyword.put(:timeout, timeout())

  @doc """
  Adds to `query`'s select, for each `{name, p, field}`, the `p` percentile
  of `field` over the group's rows, `nil` over none. `field` names a column
  of the query's subquery.
  """
  @spec select_percentiles(Ecto.Query.t(), [{atom(), float(), atom()}]) :: Ecto.Query.t()
  def select_percentiles(query, percentiles) do
    Enum.reduce(percentiles, query, fn {name, p, field}, query ->
      Ecto.Query.select_merge(query, [f], %{
        ^name =>
          fragment(
            "percentile_cont(?::float8) WITHIN GROUP (ORDER BY ?::float8)",
            ^p,
            field(f, ^field)
          )
      })
    end)
  end

  @doc "Runs a figures query, bounded by `timeout/0`."
  @spec all(Ecto.Query.t()) :: {:ok, [map()]}
  def all(query), do: {:ok, Lagrange.Resource.repo().all(query, timeout: timeout())}

  @doc "`part / whole`, or `nil` when there is no whole to divide."
  @spec ratio(number() | Decimal.t() | nil, number() | nil) :: float() | Decimal.t() | nil
  def ratio(_part, whole) when whole in [nil, 0], do: nil
  def ratio(nil, _whole), do: nil
  def ratio(%Decimal{} = part, whole), do: Decimal.div(part, whole)
  def ratio(part, whole), do: part / whole

  @doc "The group's field on a row: the split's name, or nothing for the overall group."
  @spec label(split(), term()) :: map()
  def label(nil, _key), do: %{}
  def label(split, key), do: %{split => key}

  @doc "Runs `fun` for each group, stopping at the first error."
  @spec each_group([term()], (term() -> {:ok, [map()]} | {:error, term()})) ::
          {:ok, [map()]} | {:error, term()}
  def each_group(groups, fun) do
    Enum.reduce_while(groups, {:ok, []}, fn key, {:ok, acc} ->
      case fun.(key) do
        {:ok, rows} -> {:cont, {:ok, acc ++ rows}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end
end
