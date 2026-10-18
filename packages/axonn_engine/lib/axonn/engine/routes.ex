defmodule Axonn.Engine.Routes do
  @moduledoc """
  The routes a run can take (`agents/FR-282`): each is declared by the
  pipeline that owns it (`agents/FR-394`) and names the step a run starts at.
  A route's tuning (its models, effort, prompts and escalation bounds) is
  route-scoped profile layers, not this table. `Axonn.Engine.Routes.Check`
  refuses a pipeline's table at compile time when a route starts outside
  that pipeline.
  """

  alias Axonn.Engine.Routes.Check

  alias Axonn.Engine.Pipelines

  @deciders [:person, :rule, :reader]

  @reasons [
    :size_tweak,
    :size_change,
    :size_feature,
    :size_timeout,
    :reader_failed,
    :design_reading,
    :person,
    :backfill
  ]

  @origins [:live, :replay, :house, :flow]

  @sizes %{tweak: :app_tweak, change: :app_change, feature: :app_feature}

  @doc "Every route name, across the registered pipelines."
  @spec names() :: [atom()]
  def names, do: Pipelines.route_names()

  @doc "Who may decide a run's route."
  @spec deciders() :: [atom()]
  def deciders, do: @deciders

  @doc "The closed set of reason codes a run's route is recorded with."
  @spec reasons() :: [atom()]
  def reasons, do: @reasons

  @doc "Where a run came from: a person's work, a replay, an operator's house work, or a flow."
  @spec origins() :: [atom()]
  def origins, do: @origins

  @doc "The `{role, pass}` a run on `route` starts at, or `nil` for a parked route."
  @spec start(atom()) :: {atom(), atom() | nil} | nil
  def start(route), do: start(Pipelines.route_owner(route), route)

  @doc "The `{role, pass}` a run of `pipeline` on `route` starts at, or `nil`."
  @spec start(atom() | nil, atom()) :: {atom(), atom() | nil} | nil
  def start(nil, _route), do: nil

  def start(pipeline, route),
    do: pipeline |> Pipelines.routes() |> Map.get(route) |> Check.step()

  @doc "Why a run on `route` runs no stage, as its pipeline declares it parked, or `nil`."
  @spec parked(atom()) :: String.t() | nil
  def parked(route) do
    case Pipelines.route_owner(route) do
      nil -> nil
      pipeline -> pipeline |> Pipelines.parked_routes() |> Map.get(route)
    end
  end

  @doc "Whether `pipeline` declares `route`."
  @spec declares?(atom(), atom()) :: boolean()
  def declares?(pipeline, route),
    do: Pipelines.fetch(pipeline) != :error and Map.has_key?(Pipelines.routes(pipeline), route)

  @doc """
  The roles a run on `route` does not run: on a route that starts at a role
  declaring `escalates_to`, the role it escalates to, until an escalation in
  `route_facts` brings it in (`agents/FR-289`).
  """
  @spec not_run(atom() | String.t() | nil, map() | nil) :: [atom()]
  def not_run(route, route_facts) do
    with route when not is_nil(route) <- cast(route),
         {role, nil} <- start(route),
         {target, _pass} <-
           Pipelines.capability(Pipelines.route_owner(route), role, :escalates_to),
         false <- escalated?(route_facts) do
      [target]
    else
      _runs_every_role -> []
    end
  end

  @doc "Whether `route_facts` records an escalation that brought the planner in."
  @spec escalated?(term()) :: boolean()
  def escalated?(%{"escalations" => escalations}),
    do: Enum.any?(List.wrap(escalations), &(is_map(&1) and &1["suppressed"] != true))

  def escalated?(_route_facts), do: false

  @doc "The route a reader's size takes (`studio/FR-285`)."
  @spec for_size(atom() | String.t()) :: atom() | nil
  def for_size(size) when is_binary(size),
    do: Enum.find_value(@sizes, fn {key, route} -> if Atom.to_string(key) == size, do: route end)

  def for_size(size) when is_atom(size), do: Map.get(@sizes, size)

  @doc """
  The route a run started at `role` without one was on, for a run recorded
  before routes existed.
  """
  @spec for_starting_stage(atom() | nil) :: atom() | nil
  def for_starting_stage(role) do
    pipeline = Pipelines.owner(role)
    escalation = Enum.find_value(Pipelines.stages(pipeline), &escalation(pipeline, &1.role))

    route_at(pipeline, step(role)) || route_at(pipeline, escalation)
  end

  defp escalation(pipeline, role), do: Pipelines.capability(pipeline, role, :escalates_to)

  defp step(role) do
    case Map.fetch(Pipelines.retired(), role) do
      {:ok, step} -> step
      :error -> {role, Map.get(Pipelines.unnamed_passes(), role)}
    end
  end

  defp route_at(_pipeline, nil), do: nil

  defp route_at(pipeline, step) do
    name = Pipelines.name(pipeline)
    Enum.find(names(), &(Pipelines.route_owner(&1) == name and start(name, &1) == step))
  end

  @doc "A route name from its string or atom form, or `nil`."
  @spec cast(term()) :: atom() | nil
  def cast(route) when is_atom(route), do: if(route in names(), do: route)
  def cast(route) when is_binary(route), do: Enum.find(names(), &(Atom.to_string(&1) == route))
  def cast(_other), do: nil
end
