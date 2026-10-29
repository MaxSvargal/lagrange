defmodule Lagrange.Engine.Pipelines do
  @moduledoc """
  The registry of pipelines a run can take (`agents/FR-392`, `agents/FR-393`),
  read at run time from the host's registry that
  `config :lagrange_engine, Lagrange.Engine, pipelines:` names (`engine/FR-475`).
  Every reader of a declared vocabulary or seam goes through here.
  """

  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines.Read

  @engine Lagrange.Engine.Declaration

  @type section :: Read.section()
  @type pipeline :: atom() | module() | %{pipeline: atom()}

  @doc "The entities `module` declares in `section`."
  @spec entities(module(), section()) :: [struct()]
  defdelegate entities(module, section), to: Read

  @doc """
  The entities `modules` declare in `section`, each name once. Raises a
  `Spark.Error.DslError` naming the entry and both pipelines when two of them
  declare one name, unless every declaration is `shared?: true` with the same
  label and description (`agents/FR-394`).
  """
  @spec union!([module()], section()) :: [struct()]
  defdelegate union!(modules, section), to: Read

  @doc "The host registry module the engine reads."
  @spec registry() :: module()
  def registry, do: Lagrange.Engine.Config.pipelines()

  @doc false
  @spec vocabulary(atom()) :: %{values: [atom()], details: map(), strings: map(), folded: map()}
  def vocabulary(read), do: Map.fetch!(registry().vocabularies(), read)

  @doc "The default pipeline's module."
  @spec configured() :: module()
  def configured, do: registry().configured()

  @doc "Every registered pipeline module, in config order."
  @spec declared() :: [module()]
  def declared, do: registry().declared()

  @doc "The registered pipelines and the engine's own declaration."
  @spec declarations() :: [module()]
  def declarations, do: declared() ++ [@engine]

  @doc "The default pipeline's name, or `nil` with no pipeline registered."
  @spec default() :: atom() | nil
  def default, do: registry().default_name()

  @doc false
  @spec none_registered() :: String.t()
  def none_registered,
    do:
      "no pipeline is registered: set `config :lagrange_engine, Lagrange.Engine, pipelines:` to a registry"

  @doc "Every registered pipeline's name, in config order."
  @spec names() :: [atom()]
  def names, do: registry().names()

  @doc "Every name a run may carry: the registered and the retired ones."
  @spec stored_names() :: [atom()]
  def stored_names, do: registry().stored_names()

  @doc "The pipeline a retired pipeline name reads as, or the name itself."
  @spec reads_as(atom()) :: atom()
  def reads_as(name), do: Keyword.get(registry().retired_pipelines(), name, name)

  @doc """
  The module of a pipeline given by name, module or run, a retired name read
  as its successor (`agents/FR-395`).
  """
  @spec fetch(pipeline() | nil) :: {:ok, module()} | :error
  def fetch(pipeline) do
    case Map.fetch(registry().tables(), name(pipeline)) do
      {:ok, table} -> {:ok, table.module}
      :error -> :error
    end
  end

  @doc """
  The declaration of gate `kind` as `pipeline` reads it: the pipeline's own,
  else the engine's; `nil` for a kind neither declares.
  """
  @spec gate_declaration(pipeline() | nil, atom()) :: Lagrange.Engine.Pipeline.Dsl.Gate.t() | nil
  def gate_declaration(pipeline, kind) when is_atom(kind) do
    own =
      case fetch(pipeline) do
        {:ok, module} -> Lagrange.Engine.Pipeline.Info.gates(module)
        :error -> []
      end

    Enum.find(own ++ Lagrange.Engine.Pipeline.Info.gates(@engine), &(&1.name == kind))
  end

  @doc "The run's pipeline module."
  @spec for_run(%{pipeline: atom() | nil}) :: module()
  def for_run(run), do: table!(run).module

  @doc """
  The registered name of a pipeline given by name, module or run, a retired
  name read as its successor; `nil` reads as the default.
  """
  @spec name(pipeline() | nil) :: atom()
  def name(nil), do: default()
  def name(%{pipeline: pipeline}), do: name(pipeline)

  def name(pipeline) when is_atom(pipeline) do
    registry = registry()

    cond do
      Map.has_key?(registry.tables(), pipeline) -> pipeline
      Map.has_key?(registry.by_module(), pipeline) -> Map.fetch!(registry.by_module(), pipeline)
      true -> Keyword.get(registry.retired_pipelines(), pipeline, pipeline)
    end
  end

  @doc false
  @spec table!(pipeline() | nil) :: map()
  def table!(pipeline) do
    case Map.fetch(registry().tables(), name(pipeline)) do
      {:ok, table} -> table
      :error -> raise ArgumentError, "#{inspect(pipeline)} is not a registered pipeline"
    end
  end

  @doc "The registered pipeline that declares `role`; the default for one nobody declares."
  @spec owner(atom() | nil) :: atom()
  def owner(role), do: Map.get(registry().role_owner(), role, default())

  @doc """
  Whether `pipeline` declares `value` as a role (a written role, a retired role
  or a retired stage) or as a gate kind (its own or the engine's).
  """
  @spec declares?(pipeline(), :role | :gate, atom()) :: boolean()
  def declares?(pipeline, :role, value) do
    table = table!(pipeline)

    Map.has_key?(table.role_modules, value) or Map.has_key?(table.retired_roles, value) or
      Map.has_key?(table.retired_stages, value) or value in table.roles
  end

  def declares?(pipeline, :gate, value),
    do: value in registry().engine_gates() or value in table!(pipeline).gates

  @doc """
  The stage a retired stage of `pipeline` reads as (`agents/FR-395`), followed
  to a declared one, or `nil` when `role` is not a retired stage there.
  """
  @spec stage_reads_as(pipeline(), atom()) :: atom() | nil
  def stage_reads_as(pipeline, role), do: follow(table!(pipeline).retired_stages, role, nil, 0)

  defp follow(_retired, _role, found, depth) when depth > 16, do: found

  defp follow(retired, role, found, depth) do
    case Map.fetch(retired, role) do
      {:ok, next} -> follow(retired, next, next, depth + 1)
      :error -> found
    end
  end

  @doc "The registered pipeline that declares `route`, or `nil`."
  @spec route_owner(atom() | nil) :: atom() | nil
  def route_owner(nil), do: nil

  def route_owner(route),
    do: Enum.find(names(), &Map.has_key?(Map.fetch!(registry().tables(), &1).routes, route))

  @doc "The default pipeline's stage rows, in run order; none with no pipeline registered."
  @spec stages() :: [Lagrange.Engine.Pipeline.Stage.t()]
  def stages, do: if(default(), do: stages(default()), else: [])

  @doc "A pipeline's stage rows, in run order."
  @spec stages(pipeline()) :: [Lagrange.Engine.Pipeline.Stage.t()]
  def stages(pipeline), do: table!(pipeline).stages

  @doc "Every declared role, retired roles and stages last, as `Ash.Type.Enum` values."
  @spec role_values() :: keyword(keyword())
  def role_values, do: registry().role_values()

  @doc "The roles stages are written with, across every pipeline, in config order."
  @spec written_roles() :: [atom()]
  def written_roles, do: registry().written_roles()

  @doc "Each retired role, with the `{role, pass}` its rows read as."
  @spec retired() :: %{atom() => {atom(), atom() | nil}}
  def retired, do: registry().retired()

  @doc "Each retired stage of `pipeline`, with the role it reads as."
  @spec retired_stages(pipeline()) :: %{atom() => atom()}
  def retired_stages(pipeline), do: table!(pipeline).retired_stages

  @doc "The pass a role's stage or job naming none runs, for roles that declare one."
  @spec unnamed_passes() :: %{atom() => atom()}
  def unnamed_passes, do: registry().unnamed_passes()

  @doc "Each role, a retired role or stage under the role it reads as, with its module or `nil`."
  @spec role_modules() :: %{atom() => module() | nil}
  def role_modules, do: registry().role_modules()

  @doc "Why each declared role without a module has none."
  @spec not_implemented() :: %{atom() => String.t()}
  def not_implemented, do: registry().not_implemented()

  @doc "Every declared pass, as `Ash.Type.Enum` values."
  @spec pass_values() :: keyword(keyword())
  def pass_values, do: registry().pass_values()

  @doc "Every declared gate kind, the pipelines' first, as `Ash.Type.Enum` values."
  @spec gate_values() :: keyword(keyword())
  def gate_values, do: registry().gate_values()

  @doc """
  Every artifact type a row may hold: declared by a pipeline or the engine,
  or retired, as `Ash.Type.Enum` values.
  """
  @spec artifact_values() :: keyword(keyword())
  def artifact_values, do: registry().artifact_values()

  @doc "The causes only a pipeline ends a run with, as `Ash.Type.Enum` values."
  @spec cause_values() :: keyword(keyword())
  def cause_values, do: registry().cause_values()

  @doc "Every route a registered pipeline declares."
  @spec route_names() :: [atom()]
  def route_names, do: registry().route_names()

  @doc "The route table of `pipeline`: each route and the step it starts at."
  @spec routes(pipeline()) :: %{atom() => term()}
  def routes(pipeline), do: table!(pipeline).routes

  @doc false
  @spec parked_routes(pipeline()) :: %{atom() => String.t()}
  def parked_routes(pipeline), do: table!(pipeline).parked

  @doc "Whether an open gate of `kind` expires after `Lagrange.Engine.Gates.wait_seconds/0`."
  @spec gate_expires?(atom()) :: boolean()
  def gate_expires?(kind), do: kind not in registry().unexpiring()

  @doc "Whether a run of `pipeline` belongs to a thread (`agents/FR-398`)."
  @spec conversation?(pipeline() | nil) :: boolean()
  def conversation?(pipeline), do: table!(pipeline).conversation?

  @doc """
  `pipeline`'s stage slots and whether its runs take a tenant slot
  (`agents/FR-397`). An MFA cap is called now; an undeclared one is the stage
  runner's configured concurrency.
  """
  @spec capacity(pipeline() | nil) :: %{stage_cap: pos_integer(), holds_tenant_slot?: boolean()}
  def capacity(pipeline) do
    %{stage_cap: cap, holds_tenant_slot?: holds?} = table!(pipeline).capacity
    %{stage_cap: resolve_cap(cap), holds_tenant_slot?: holds?}
  end

  @doc "Whether a run of `pipeline` takes a tenant slot (`agents/FR-397`)."
  @spec holds_tenant_slot?(pipeline() | nil) :: boolean()
  def holds_tenant_slot?(pipeline), do: table!(pipeline).capacity.holds_tenant_slot?

  @doc false
  @spec resolve_cap(term()) :: term()
  def resolve_cap({module, function, args}), do: apply(module, function, args)
  def resolve_cap(cap) when is_integer(cap), do: cap
  def resolve_cap(nil), do: Lagrange.Engine.StageRunner.config(:concurrency)

  @doc "The profile subjects `pipeline`'s roles declare, in role order."
  @spec subjects(pipeline()) :: [String.t()]
  def subjects(pipeline) do
    table = table!(pipeline)
    table.roles |> Enum.flat_map(&capability(table.name, &1, :subjects)) |> Enum.uniq()
  end

  @doc "The profile subjects every registered pipeline's roles declare."
  @spec declared_subjects() :: [String.t()]
  def declared_subjects, do: names() |> Enum.flat_map(&subjects/1) |> Enum.uniq()

  @doc "Who answers a decided gate of `kind`, or `nil` when the engine does."
  @spec gate_answer(atom()) :: {module(), atom()} | nil
  def gate_answer(kind), do: Map.get(registry().gate_answers(), kind)

  @doc """
  The value `role` declares for `option` in `pipeline` (`engine/FR-428`), a
  retired role read as the role it reads as, the option's default for a role
  declaring none. An unregistered pipeline module is read directly.
  """
  @spec capability(pipeline() | nil, atom() | nil, atom()) :: term()
  def capability(pipeline, role, option) do
    default = Keyword.fetch!(Read.capability_defaults(), option)

    case Map.fetch(capabilities(source(pipeline, role)), role) do
      {:ok, declared} -> Map.get(declared, option, default)
      :error -> default
    end
  end

  defp source(%{pipeline: pipeline}, _role), do: pipeline
  defp source(pipeline, role) when is_map(pipeline), do: owner(role)
  defp source(pipeline, _role), do: pipeline

  @doc "The roles of `pipeline` whose `option` is not its default, retired roles included."
  @spec roles_with(pipeline() | nil, atom()) :: [atom()]
  def roles_with(pipeline, option) do
    default = Keyword.fetch!(Read.capability_defaults(), option)

    for {role, declared} <- capabilities(pipeline),
        Map.get(declared, option, default) not in [default, false, nil, []],
        do: role
  end

  @doc "The first written role of `pipeline` whose `option` equals `value`, or `nil`."
  @spec role_where(pipeline() | nil, atom(), term()) :: atom() | nil
  def role_where(pipeline, option, value) do
    caps = capabilities(pipeline)
    Enum.find(roles_of(pipeline), &(Map.get(Map.get(caps, &1, %{}), option) == value))
  end

  defp roles_of(pipeline) when is_atom(pipeline) and not is_nil(pipeline) do
    case Map.fetch(registry().tables(), name(pipeline)) do
      {:ok, table} -> table.roles
      :error -> pipeline |> Info.stages() |> Enum.map(& &1.role) |> Enum.uniq()
    end
  end

  defp roles_of(pipeline), do: table!(pipeline).roles

  defp capabilities(pipeline) when is_atom(pipeline) and not is_nil(pipeline) do
    case Map.fetch(registry().tables(), name(pipeline)) do
      {:ok, table} -> table.capabilities
      :error -> Read.capabilities(pipeline)
    end
  end

  defp capabilities(pipeline), do: table!(pipeline).capabilities

  @doc "The gate kinds whose questions and answers join a run's conversation, across pipelines."
  @spec conversation_gates() :: [atom()]
  def conversation_gates, do: registry().conversation_gates()

  @doc "The gates of `pipeline` a `map` step over the product's items feeds."
  @spec map_gates(pipeline() | nil) :: [atom()]
  def map_gates(pipeline \\ nil), do: table!(pipeline).map_gates

  @doc "The run kind of `pipeline` a run reached no stage declaring one has, or `nil`."
  @spec default_run_kind(pipeline() | nil) :: atom() | nil
  def default_run_kind(pipeline \\ nil), do: table!(pipeline).default_run_kind

  @doc "The route a run of `pipeline` takes when its caller names none: the first it declares."
  @spec default_route(pipeline() | nil) :: atom() | nil
  def default_route(pipeline \\ nil), do: table!(pipeline).default_route

  @doc "The profile layers every registered pipeline adds."
  @spec layers() :: [Lagrange.Engine.Pipeline.Dsl.Layer.t()]
  def layers, do: :layers |> per_pipeline() |> Enum.uniq_by(& &1.name)

  @doc "Every profile layer with its scope, lowest first (`engine/FR-428`)."
  @spec layer_order() :: keyword(atom())
  def layer_order, do: registry().layer_order()

  @doc "The precondition naming a stage that works in the run's workspace."
  @spec workspace_precondition(pipeline() | nil) :: atom() | nil
  def workspace_precondition(pipeline \\ nil), do: table!(pipeline).workspace_precondition

  @doc "The module implementing `Lagrange.Engine.Lifecycle` for `pipeline`, or `nil`."
  @spec lifecycle(pipeline() | nil) :: module() | nil
  def lifecycle(pipeline \\ nil), do: hook(pipeline, :lifecycle)

  @doc "The module implementing `Lagrange.Engine.Restorable` for `pipeline`, or `nil`."
  @spec restore(pipeline() | nil) :: module() | nil
  def restore(pipeline \\ nil), do: hook(pipeline, :restore)

  @doc "The rules `Lagrange.Engine.Invariants` runs, across every pipeline."
  @spec invariants() :: [module()]
  def invariants, do: :invariants |> per_pipeline() |> Enum.uniq()

  @doc false
  @spec event_kinds() :: [atom()]
  def event_kinds, do: :event_kinds |> per_pipeline() |> Enum.uniq()

  @doc false
  @spec fragment_modules() :: [module()]
  def fragment_modules, do: :fragments |> per_pipeline() |> Enum.uniq()

  @doc "The module implementing `Lagrange.Engine.PromptSource` for `pipeline`, or `nil`."
  @spec prompt_source(pipeline() | nil) :: module() | nil
  def prompt_source(pipeline \\ nil), do: hook(pipeline, :prompt)

  @doc """
  The values of the inputs `role` declares in the prompt source `source`,
  as one map, given `given` (`platform/FR-036/S2`). An empty value is left out,
  and a role that declares none gets `%{}` without the source being asked.
  """
  @spec declared_inputs(module() | nil, atom(), map()) :: %{String.t() => term()}
  def declared_inputs(source, role, given) do
    case call(source, :declared, [role], []) do
      [] ->
        %{}

      names ->
        source
        |> call(:inputs, [role, given], %{})
        |> Map.take(names)
        |> Map.reject(fn {_name, value} -> value in [nil, "", [], %{}] end)
    end
  end

  @doc "The module implementing `Lagrange.Engine.ProfileSource` for `pipeline`, or `nil`."
  @spec profile_source(pipeline() | nil) :: module() | nil
  def profile_source(pipeline \\ nil), do: hook(pipeline, :profile)

  @doc "The module implementing `Lagrange.Engine.Observer` for `pipeline`, or `nil`."
  @spec observer(pipeline() | nil) :: module() | nil
  def observer(pipeline \\ nil), do: hook(pipeline, :observer)

  @doc """
  The `{pipeline, stage}` entries of `baseline` that no registered pipeline
  declares as a stage or a retired stage (`agents/FR-395`).
  """
  @spec check_stage_baseline(%{atom() => [atom()]}) :: :ok | {:error, [{atom(), atom()}]}
  def check_stage_baseline(baseline) do
    missing =
      for {pipeline, stages} <- baseline,
          stage <- stages,
          not declared_stage?(pipeline, stage),
          do: {pipeline, stage}

    if missing == [], do: :ok, else: {:error, missing}
  end

  defp declared_stage?(pipeline, stage) do
    case Map.fetch(registry().tables(), name(pipeline)) do
      {:ok, table} -> stage in table.roles or Map.has_key?(table.retired_stages, stage)
      :error -> false
    end
  end

  @doc """
  Calls `seam`'s `function` with `args` when the declared module exports it,
  and answers `default` otherwise.
  """
  @spec call(module() | nil, atom(), list(), term()) :: term()
  def call(nil, _function, _args, default), do: default

  def call(module, function, args, default) do
    if Code.ensure_loaded?(module) and function_exported?(module, function, length(args)),
      do: apply(module, function, args),
      else: default
  end

  defp hook(nil, key), do: if(default(), do: Map.fetch!(table!(nil), key))
  defp hook(pipeline, key), do: Map.fetch!(table!(pipeline), key)

  defp per_pipeline(key) do
    tables = registry().tables()
    Enum.flat_map(names(), &Map.fetch!(Map.fetch!(tables, &1), key))
  end
end
