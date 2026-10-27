defmodule Lagrange.Observability.Declarations do
  @moduledoc """
  The declarations a metric name can point at (`observability/FR-002`):
  actions, flows and their steps, checks, gates and tools, effects, ports,
  funnel steps, queues and objectives. Read once and cached.
  """
  @moduledoc tier: :internal

  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Objectives

  @cache {__MODULE__, :all}

  @type flow :: %{
          name: atom(),
          module: module(),
          steps: [atom()],
          checks: [atom()],
          gates: [atom()],
          tools: [atom()],
          slos: [struct()]
        }

  @type t :: %{
          flows: [flow()],
          actions: [{atom(), atom(), atom(), module()}],
          resources: [module()],
          effects: [atom()],
          ports: [{atom(), [atom()]}],
          funnels: [{atom(), atom()}],
          queues: [atom()]
        }

  @doc "Every declaration, cached for the node's life."
  @spec all() :: t()
  def all do
    case :persistent_term.get(@cache, nil) do
      nil ->
        built = build()
        :persistent_term.put(@cache, built)
        built

      built ->
        built
    end
  end

  @doc "Forgets the cache, so the next read sees changed config."
  @spec reset() :: :ok
  def reset do
    :persistent_term.erase(@cache)
    :persistent_term.erase({__MODULE__, :index})
    :ok
  end

  @doc "The declarations as strings, for reading a name back (`Lagrange.Observability.Names`)."
  @spec index() :: map()
  def index do
    case :persistent_term.get({__MODULE__, :index}, nil) do
      nil ->
        built = build_index(all())
        :persistent_term.put({__MODULE__, :index}, built)
        built

      built ->
        built
    end
  end

  defp build_index(all) do
    s = &Atom.to_string/1
    set = fn list -> MapSet.new(list, s) end

    %{
      domains: MapSet.new(all.actions, &s.(elem(&1, 0))),
      resources: MapSet.new(all.actions, &{s.(elem(&1, 0)), s.(elem(&1, 1))}),
      actions: MapSet.new(all.actions, &{s.(elem(&1, 0)), s.(elem(&1, 1)), s.(elem(&1, 2))}),
      flows:
        Map.new(all.flows, fn flow ->
          {s.(flow.name),
           %{
             steps: set.(flow.steps),
             checks: set.(flow.checks),
             gates: set.(flow.gates),
             tools: set.(flow.tools)
           }}
        end),
      ports: Map.new(all.ports, fn {port, callbacks} -> {s.(port), set.(callbacks)} end),
      effects: set.(all.effects),
      funnel_names: MapSet.new(all.funnels, &s.(elem(&1, 0))),
      funnels: MapSet.new(all.funnels, fn {f, step} -> {s.(f), s.(step)} end),
      queues: set.(all.queues),
      hand_written:
        MapSet.new(
          Lagrange.Observability.Catalog.hand_written() ++ Lagrange.Observability.Catalog.external(),
          fn event -> Enum.map(event, s) end
        )
    }
  end

  @doc "The flow named `name`, or `nil`."
  @spec flow(atom()) :: flow() | nil
  def flow(name), do: Enum.find(all().flows, &(&1.name == name))

  defp build do
    resources = resources()

    %{
      flows: Lagrange.Observability.engine(:flows, [], []),
      resources: resources,
      actions: actions(resources),
      effects: resources |> Enum.flat_map(&Effects.Info.effects/1) |> Enum.map(& &1.name),
      ports: ports(),
      funnels:
        resources
        |> Enum.flat_map(&Objectives.funnels/1)
        |> Enum.map(&{&1.name, &1.step})
        |> Enum.uniq(),
      queues: queues()
    }
  end

  defp resources do
    Lagrange.Config.ash_domains()
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.uniq()
  end

  defp actions(resources) do
    for resource <- resources,
        domain = Ash.Resource.Info.domain(resource),
        action <- Ash.Resource.Info.actions(resource),
        do:
          {Ash.Domain.Info.short_name(domain), Ash.Resource.Info.short_name(resource),
           action.name, resource}
  end

  defp ports do
    for {port, module} <- Lagrange.Observability.engine(:ports, [], []) do
      {port, if(module, do: callbacks(module), else: [])}
    end
  end

  defp callbacks(module) do
    behaviours =
      if Code.ensure_loaded?(module),
        do: module.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten(),
        else: []

    from_behaviours =
      for behaviour <- behaviours,
          Code.ensure_loaded?(behaviour),
          function_exported?(behaviour, :behaviour_info, 1),
          {name, _arity} <- behaviour.behaviour_info(:callbacks),
          do: name

    case from_behaviours do
      [] when behaviours == [] ->
        if Code.ensure_loaded?(module),
          do: module.__info__(:functions) |> Keyword.keys() |> Enum.uniq(),
          else: []

      names ->
        Enum.uniq(names)
    end
  end

  defp queues do
    case Lagrange.Config.get_env(Lagrange.Config.product_app(), Oban, [])[:queues] do
      queues when is_list(queues) -> Keyword.keys(queues)
      _none -> []
    end
  end
end
