defmodule Lagrange.Engine.Registry do
  @moduledoc """
  Builds a host's pipeline registry while the host compiles (`engine/FR-475`):
  `use Lagrange.Engine.Registry, default: ..., pipelines: [...], retired: [...]`
  (`default:` left out only with no pipelines)
  reads every pipeline beside `Lagrange.Engine.Declaration`, raises on a registry
  error so the host's build stops, and defines one zero-arity function per
  table. `Lagrange.Engine.Pipelines` reads the configured one at run time.
  `retired_flows:` names the flows deleted whole, whose register rows the
  `flow steps` gate accepts (`agents/FR-544`).
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines.Read

  @engine Lagrange.Engine.Declaration

  @vocabularies [
    :role_values,
    :pass_values,
    :gate_values,
    :cause_values,
    :artifact_values,
    :stored_names,
    :route_names,
    :layer_names
  ]

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @lagrange_registry_pipelines Keyword.fetch!(opts, :pipelines)

      for module <- [Lagrange.Engine.Declaration | @lagrange_registry_pipelines] do
        Code.eval_quoted(quote(do: unquote(module).spark_dsl_config()), [], __ENV__)
      end

      for {key, value} <-
            Lagrange.Engine.Registry.build!(
              Keyword.get(opts, :default),
              @lagrange_registry_pipelines,
              Keyword.get(opts, :retired, [])
            ) do
        @doc false
        def unquote(key)(), do: unquote(Macro.escape(value))
      end

      @doc false
      def retired_flows, do: unquote(Keyword.get(opts, :retired_flows, []))
    end
  end

  @doc """
  Every table of the registry of `pipelines`, keyed by the function that
  answers it. Raises `ArgumentError` or `Spark.Error.DslError` on a registry
  error.
  """
  @spec build!(module() | nil, [module()], keyword(atom())) :: keyword()
  def build!(default, pipelines, retired) do
    unless default in pipelines or {default, pipelines} == {nil, []} do
      raise ArgumentError,
            "config :lagrange_engine, :pipeline names #{inspect(default)}, which :pipelines does not list"
    end

    for module <- pipelines, error <- Read.ladder_errors(module), do: raise(error)

    named =
      Enum.map(pipelines, fn module ->
        case Info.pipeline_name(module) do
          nil -> raise ArgumentError, "#{inspect(module)} declares no pipeline_name"
          name -> {name, module}
        end
      end)

    for {name, [first, second | _rest]} <- Enum.group_by(named, &elem(&1, 0), &elem(&1, 1)) do
      raise ArgumentError,
            "#{inspect(first)} and #{inspect(second)} both resolve to the pipeline_name #{inspect(name)}"
    end

    tables = Map.new(named, fn {name, module} -> {name, Read.table(module)} end)

    by_module = Map.new(tables, fn {name, table} -> {table.module, name} end)
    names = Enum.map(pipelines, &Map.fetch!(by_module, &1))

    check_retired!(retired, tables)

    for name <- names, table = Map.fetch!(tables, name) do
      Lagrange.Engine.Routes.Check.check!(table.routes, table.stages, Map.keys(table.parked))
    end

    gate_values =
      for gate <- Read.union!(pipelines ++ [@engine], :gates),
          do: {gate.name, label: gate.label, description: gate.description}

    for {name, words} <- gate_values, not is_binary(words[:label]) do
      raise ArgumentError, "gate #{inspect(name)} of a registered pipeline declares no label"
    end

    layer_order =
      names
      |> Enum.flat_map(&Map.fetch!(tables, &1).layers)
      |> Enum.uniq_by(& &1.name)
      |> Lagrange.Engine.Profiles.Layers.order()

    values = [
      role_values: role_values(pipelines),
      pass_values:
        for(
          pass <- Read.union!(pipelines, :passes),
          do: {pass.name, label: pass.label, description: pass.description}
        ),
      gate_values: gate_values,
      cause_values:
        for(
          cause <- Read.union!([@engine | pipelines], :causes),
          do: {cause.name, label: cause.label, description: cause.description}
        ),
      artifact_values: artifact_values(pipelines),
      stored_names: names ++ Keyword.keys(retired),
      route_names: Enum.map(Read.union!(pipelines, :routes), & &1.name),
      layer_names: Keyword.keys(layer_order)
    ]

    values ++
      [
        configured: default,
        declared: pipelines,
        retired_pipelines: retired,
        tables: tables,
        by_module: by_module,
        default_name: Map.get(by_module, default),
        names: names,
        layer_order: layer_order,
        role_owner: role_owner(names, tables),
        written_roles: names |> Enum.flat_map(&Map.fetch!(tables, &1).roles) |> Enum.uniq(),
        retired: merged(names, tables, :retired_roles),
        unnamed_passes: merged(names, tables, :unnamed),
        role_modules: role_modules(names, tables),
        not_implemented: merged(names, tables, :not_implemented),
        gate_answers:
          tables
          |> Map.values()
          |> Enum.map(& &1.answers)
          |> Enum.reduce(
            %{
              budget_reached: {Lagrange.Engine.Budget, :answer},
              paused: {Lagrange.Engine.Pause, :answer}
            },
            &Map.merge(&2, &1)
          ),
        engine_gates: Enum.map(Info.gates(@engine), & &1.name),
        unexpiring: tables |> Map.values() |> Enum.flat_map(& &1.unexpiring) |> Enum.uniq(),
        conversation_gates: tables |> Map.values() |> Enum.flat_map(& &1.conversation_gates),
        vocabularies: Map.new(@vocabularies, &{&1, vocabulary(Keyword.fetch!(values, &1))})
      ]
  end

  defp check_retired!(retired, tables) do
    for {retired_name, successor} <- retired do
      cond do
        Map.has_key?(tables, retired_name) ->
          raise ArgumentError, "retired pipeline #{inspect(retired_name)} is still registered"

        not Map.has_key?(tables, successor) ->
          raise ArgumentError,
                "retired pipeline #{inspect(retired_name)} reads as #{inspect(successor)}, " <>
                  "which is not registered"

        true ->
          :ok
      end
    end
  end

  defp role_modules(names, tables) do
    live = merged(names, tables, :role_modules)

    retired =
      for {name, {reads_as, _pass}} <- merged(names, tables, :retired_roles),
          into: %{},
          do: {name, Map.get(live, reads_as)}

    stages =
      for table <- Map.values(tables),
          {name, reads_as} <- table.retired_stages,
          into: %{},
          do: {name, Map.get(live, reads_as)}

    live |> Map.merge(retired) |> Map.merge(stages)
  end

  defp merged(names, tables, key) do
    names
    |> Enum.map(&Map.fetch!(Map.fetch!(tables, &1), key))
    |> Enum.reduce(%{}, &Map.merge(&2, &1))
  end

  defp role_owner(names, tables) do
    for name <- names,
        table = Map.fetch!(tables, name),
        role <- table.roles ++ Map.keys(table.retired_roles) ++ Map.keys(table.retired_stages),
        reduce: %{} do
      acc -> Map.put_new(acc, role, name)
    end
  end

  defp role_values(pipelines) do
    {retired_roles, written_roles} =
      pipelines |> Read.union!(:roles) |> Enum.split_with(& &1.retired?)

    for(
      role <- written_roles ++ retired_roles,
      do: {role.name, label: role.label, description: role.description}
    ) ++
      for stage <- Read.union!(pipelines, :retired_stages) do
        {stage.name,
         label: stage.label || stage.name |> to_string() |> String.capitalize(),
         description: stage.description}
      end
  end

  defp artifact_values(pipelines) do
    for artifact <- Read.union!(pipelines ++ [@engine], :artifacts) do
      {artifact.name,
       label: artifact.label || artifact.name |> to_string() |> String.replace("_", " "),
       description: artifact.description}
    end
  end

  defp vocabulary(values) do
    list = Ash.Type.Enum.build_values_list(values)
    first = Enum.reverse(list)

    %{
      values: list,
      details: Ash.Type.Enum.build_values_map(values),
      strings: Map.new(list, &{to_string(&1), &1}),
      folded: Map.new(first, &{&1 |> to_string() |> String.downcase(), &1})
    }
  end
end
