defmodule Lagrange.Engine.Pipelines.Read do
  @moduledoc """
  Reads pipeline declarations for `Lagrange.Engine.Pipelines` while it compiles:
  one pipeline's tables, and the union of one section across pipelines
  (`agents/FR-394`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Executors.Model.Info, as: Model
  alias Lagrange.Engine.Pipeline.Dsl
  alias Lagrange.Engine.Pipeline.Dsl.Verifiers.Support
  alias Lagrange.Engine.Pipeline.Info

  @sections [:roles, :passes, :gates, :causes, :routes, :retired_stages, :artifacts]

  @type section ::
          :roles | :passes | :gates | :causes | :routes | :retired_stages | :artifacts

  @doc "The entities `module` declares in `section`."
  @spec entities(module(), section()) :: [struct()]
  def entities(module, :roles), do: Info.all_roles(module)
  def entities(module, :passes), do: Info.passes(module)
  def entities(module, :gates), do: Info.gates(module)
  def entities(module, :causes), do: Info.causes(module)
  def entities(module, :routes), do: Info.routes(module)
  def entities(module, :retired_stages), do: Info.retired_stages(module)
  def entities(module, :artifacts), do: Info.all_artifacts(module)

  @doc """
  The entities `modules` declare in `section`, each name once. Raises a
  `Spark.Error.DslError` naming the entry and both pipelines when two of them
  declare one name, unless every declaration is `shared?: true` with the same
  label and description (`agents/FR-394`).
  """
  @spec union!([module()], section()) :: [struct()]
  def union!(modules, section) when section in @sections do
    declared = for module <- modules, entity <- entities(module, section), do: {module, entity}

    declared
    |> Enum.group_by(fn {_module, entity} -> entity.name end)
    |> Enum.each(fn {_name, owners} -> check_shared!(owners, section) end)

    declared |> Enum.map(&elem(&1, 1)) |> Enum.uniq_by(& &1.name)
  end

  defp check_shared!([_one], _section), do: :ok

  defp check_shared!([{first_module, first} | _] = owners, section) do
    words = fn entity -> {Map.get(entity, :label), Map.get(entity, :description)} end

    shared? =
      Enum.all?(owners, fn {_module, entity} ->
        Map.get(entity, :shared?, false) and words.(entity) == words.(first)
      end)

    if not shared? do
      names = Enum.map_join(owners, " and ", fn {module, _entity} -> label(module) end)

      raise Spark.Error.DslError,
        module: first_module,
        path: [section, first.name],
        message:
          "#{inspect(first.name)} is declared in #{section} by #{names}; declare it once, " <>
            "or mark every declaration `shared?: true` with the same label and description"
    end
  end

  defp label(module), do: to_string(Info.pipeline_name(module) || inspect(module))

  @configured_ladders :lagrange_engine
                      |> Application.compile_env([Lagrange.Engine.Roles.Model, :efforts], [])
                      |> Keyword.keys()

  @doc """
  One error per stage of `module` whose `ladder` is neither a configured
  effort ladder nor a declared role (`engine/FR-428`).
  """
  @spec ladder_errors(module()) :: [Spark.Error.DslError.t()]
  def ladder_errors(module) do
    roles = for role <- Info.all_roles(module), not role.retired?, do: role.name

    for stage <- Info.stage_entities(module),
        stage.ladder != nil,
        stage.ladder not in (@configured_ladders ++ roles) do
      Spark.Error.DslError.exception(
        module: module,
        path: [:pipeline, :stage, stage.role],
        message:
          "stage #{Support.name({stage.role, stage.pass})}: ladder #{inspect(stage.ladder)} " <>
            "is neither a configured effort ladder nor a declared role"
      )
    end
  end

  @doc "One pipeline's stages, roles, routes and seams, read once."
  @spec table(module()) :: map()
  def table(module) do
    stages = Info.stages(module)
    roles = Info.all_roles(module)

    implementations =
      for stage <- Info.stage_entities(module),
          stage.implementation,
          into: %{},
          do: {stage.role, stage.implementation}

    %{
      module: module,
      name: Info.pipeline_name(module),
      stages: stages,
      roles: stages |> Enum.map(& &1.role) |> Enum.uniq(),
      role_modules:
        for(
          %Dsl.Role{retired?: false} = r <- roles,
          into: %{},
          do: {r.name, r.module || Map.get(implementations, r.name)}
        ),
      retired_roles:
        for(
          %Dsl.Role{retired?: true} = r <- roles,
          into: %{},
          do: {r.name, {r.reads_as, r.pass}}
        ),
      not_implemented:
        for(
          %Dsl.Role{module: nil, not_implemented: reason} = r <- roles,
          reason,
          into: %{},
          do: {r.name, reason}
        ),
      unnamed:
        for(
          %Dsl.Role{unnamed_pass: pass} = r <- roles,
          pass != nil,
          into: %{},
          do: {r.name, pass}
        ),
      retired_stages: for(r <- Info.retired_stages(module), into: %{}, do: {r.name, r.reads_as}),
      gates: Enum.map(Info.gates(module), & &1.name),
      unexpiring: for(g <- Info.gates(module), not g.expires?, do: g.name),
      conversation_gates: for(g <- Info.gates(module), g.conversation, do: g.name),
      map_gates: for(g <- Info.gates(module), g.map, do: g.name),
      capabilities: capabilities(module),
      default_run_kind: Spark.Dsl.Extension.get_opt(module, [:identity], :default_run_kind, nil),
      layers: layers(module),
      conversation?: Info.conversation?(module),
      capacity: Info.capacity(module),
      answers: for(g <- Info.gates(module), g.answer, into: %{}, do: {g.name, g.answer}),
      routes: for(r <- Info.routes(module), into: %{}, do: {r.name, r.start}),
      parked: for(r <- Info.routes(module), r.parked, into: %{}, do: {r.name, r.parked}),
      event_kinds: for(c <- Info.checks(module), kind <- c.records, uniq: true, do: kind),
      default_route: Enum.find_value(Info.routes(module), & &1.name),
      workspace_precondition: option(Info.pipeline_workspace_precondition(module)),
      lifecycle: option(Info.lifecycle_module(module)),
      restore: option(Info.lifecycle_restore(module)),
      invariants: option(Info.lifecycle_invariants(module)) || [],
      survivors: option(Info.lifecycle_survivors(module)) || [],
      prompt: option(Info.prompt_module(module)),
      fragments: option(Info.prompt_fragments(module)) || [],
      profile: option(Info.profile_module(module)),
      observer: option(Info.observe_module(module))
    }
  end

  @capabilities Lagrange.Engine.RoleOptions.defaults()

  @doc "The role options of `engine/FR-428` and their defaults (`engine/FR-470`)."
  @spec capability_defaults() :: keyword()
  def capability_defaults, do: @capabilities

  @doc "Each role's options, a retired role under the role it reads as."
  @spec capabilities(module()) :: %{atom() => map()}
  def capabilities(module) do
    roles = Info.all_roles(module)

    live =
      for %Dsl.Role{retired?: false} = role <- roles,
          into: %{},
          do: {role.name, options(module, role)}

    for %Dsl.Role{retired?: true, name: name, reads_as: reads_as} <- roles,
        Map.has_key?(live, reads_as),
        into: live,
        do: {name, Map.fetch!(live, reads_as)}
  end

  defp options(module, role) do
    model = Model.role_options(module, role.name)

    Map.new(@capabilities, fn {key, _default} ->
      {key, Keyword.get(model, key, Map.get(role, key))}
    end)
  end

  @doc "The profile layers `module` adds, in declaration order."
  @spec layers(module()) :: [Dsl.Layer.t()]
  def layers(module),
    do: module |> Info.profile() |> Enum.filter(&match?(%Dsl.Layer{}, &1))

  defp option({:ok, value}), do: value
  defp option(:error), do: nil
end
