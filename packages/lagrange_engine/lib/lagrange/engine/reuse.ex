defmodule Lagrange.Engine.Reuse do
  @moduledoc """
  A stage's key from what it is about to run on, and the stored artifacts
  that key finds (`engine/FR-404`, `agents/FR-406`, `agents/FR-407`,
  `agents/FR-408`). A hit finishes the stage with them and its executor is
  never called; anything doubtful is a miss and the stage runs.
  """
  @moduledoc tier: :internal
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Executor.Recording
  alias Lagrange.Engine.Key
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Dsl
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Subjects
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts

  @unreadable [:lagrange, :engine, :artifact, :reuse_unreadable]

  @type stage_like :: %{
          required(:role) => atom(),
          optional(:pass) => atom() | nil,
          optional(:attempt) => pos_integer(),
          optional(:input) => map() | nil
        }

  @doc """
  The key of the stage `stage` describes in `run`, or `nil` when a component
  cannot be derived. `profiles` is a registry context already read for the
  run; without one the registry is read here. A replay run's stage is keyed
  under the executor version its imported recordings were made under
  (`engine/FR-419/S4`).
  """
  @spec stage_key(Engine.Run.t(), stage_like(), Profiles.Context.t() | nil) :: Key.t() | nil
  def stage_key(run, stage, profiles \\ nil) do
    pipeline = Pipelines.for_run(run)
    step = {stage.role, Map.get(stage, :pass)}
    decl = Pipeline.stage_at(run, step)
    identity = replayed_version(run, Executor.identity(pipeline, step))

    Key.stage(%{
      tenant_id: run.tenant_id,
      pipeline: Pipelines.name(run),
      declaration: declaration(run, decl, identity),
      consumed: consumed(run, stage, decl),
      input: Map.get(stage, :input) || %{},
      profile: profile(run, stage, identity, profiles),
      executor: identity.executor_id,
      version: identity.version
    })
  catch
    :underivable ->
      nil

    kind, reason ->
      Logger.warning(
        "agents: no key for stage #{inspect(stage.role)} of run #{run.id}: " <>
          Exception.format_banner(kind, reason)
      )

      nil
  end

  defp replayed_version(%{executor_mode: :replay, id: run_id, tenant_id: tenant_id}, identity)
       when is_binary(run_id) do
    case Recording.imported_version(tenant_id, run_id, identity.executor_id) do
      nil -> identity
      version -> %{identity | version: version}
    end
  end

  defp replayed_version(_run, identity), do: identity

  @doc """
  What the stored artifacts say about `stage`: `:ineligible` when its
  products are not reusable, `:miss`, or the source stage and its artifacts
  by type.
  """
  @spec lookup(Engine.Run.t(), Stage.t(), Lagrange.Scope.t()) ::
          :ineligible | :miss | {:hit, Stage.t(), %{atom() => Artifact.t()}}
  def lookup(run, %Stage{} = stage, scope) do
    case reusable_types(run, stage) do
      [] -> :ineligible
      _types when is_nil(stage.key) -> :miss
      types -> find(stage, types, scope)
    end
  end

  @doc """
  Finishes `context`'s stage from stored artifacts when its key finds them,
  else answers `run.()`. `retry: true`, `mode: :replay`, a replay run or a
  run that records or replays its executor calls skips the lookup.
  """
  @spec perform(Context.t(), keyword(), (-> result)) :: {:reused, Stage.t()} | result
        when result: term()
  def perform(%Context{run: run, stage: stage, scope: scope} = context, opts, run_fun) do
    if skip?(run, stage, opts) do
      run_fun.()
    else
      case lookup(run, stage, scope) do
        {:hit, source, artifacts} -> take(context, source, artifacts, run_fun)
        _miss -> run_fun.()
      end
    end
  end

  defp skip?(run, stage, opts) do
    Keyword.get(opts, :retry, false) or Keyword.get(opts, :mode) == :replay or
      Map.get(run, :origin) == :replay or Map.get(run, :executor_mode) in [:record, :replay] or
      not is_nil(stage.outcome)
  end

  defp take(%Context{run: run, stage: stage, scope: scope}, source, artifacts, run_fun) do
    case Enum.find_value(artifacts, fn {_type, artifact} -> unreadable(artifact) end) do
      nil ->
        case reuse(run, stage, source, artifacts, scope) do
          {:ok, stage} ->
            {:reused, stage}

          {:error, reason} ->
            Logger.warning("agents: stage #{stage.id} could not reuse: #{inspect(reason)}")
            run_fun.()
        end

      {artifact, reason} ->
        :telemetry.execute(@unreadable, %{count: 1}, %{
          stage_id: stage.id,
          artifact_id: artifact.id,
          type: artifact.type,
          reason: reason
        })

        Logger.warning(
          "agents: stored #{inspect(artifact.type)} #{artifact.id} is unreadable " <>
            "(#{inspect(reason)}); stage #{stage.id} runs"
        )

        run_fun.()
    end
  end

  defp unreadable(%Artifact{} = artifact) do
    case Artifacts.read(artifact) do
      {:ok, content} ->
        if digest(artifact, content) == artifact.digest,
          do: nil,
          else: {artifact, :digest_mismatch}

      {:error, reason} ->
        {artifact, reason}
    end
  end

  defp digest(%Artifact{storage: :inline}, content), do: Digest.canonical(content)
  defp digest(%Artifact{storage: :object}, %{body: body}), do: Lagrange.Checksum.sha256(body)
  defp digest(%Artifact{}, _content), do: nil

  defp reuse(run, stage, source, artifacts, scope) do
    Events.transact([Stage, Artifact], fn ->
      with {:ok, finished} <-
             Engine.finish_reused_stage(
               stage,
               source.id,
               %{output: StageProducts.get(source, :output)},
               scope: scope
             ),
           :ok <- record(run, finished, artifacts, scope) do
        finished
      end
    end)
  end

  defp record(run, stage, artifacts, scope) do
    Enum.reduce_while(artifacts, :ok, fn {type, artifact}, :ok ->
      attrs = %{
        run_id: run.id,
        stage_id: stage.id,
        type: type,
        storage: artifact.storage,
        content: artifact.content,
        ref: artifact.ref,
        media_type: artifact.media_type,
        byte_size: artifact.byte_size,
        digest: artifact.digest,
        key: artifact.key,
        reused_from_id: artifact.id
      }

      case Engine.record_artifact(attrs, scope: scope) do
        {:ok, artifact} ->
          Artifacts.announce(artifact)
          {:cont, :ok}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp find(stage, types, scope) do
    found =
      Enum.map(types, fn type ->
        key = stage.key |> Key.artifact(type, :by_key) |> Key.to_string()

        with {:ok, [newest | _]} <- Engine.artifacts_for_key(key, scope: scope),
             {:ok, root} <- root(newest, scope) do
          {type, root}
        else
          _none -> nil
        end
      end)

    with false <- Enum.any?(found, &is_nil/1),
         [stage_id] <- found |> Enum.map(fn {_type, root} -> root.stage_id end) |> Enum.uniq(),
         false <- is_nil(stage_id),
         {:ok, %Stage{outcome: :ok} = source} <- Engine.get_stage(stage_id, scope: scope) do
      {:hit, source, Map.new(found)}
    else
      _miss -> :miss
    end
  end

  defp root(%Artifact{reused_from_id: nil} = artifact, _scope), do: {:ok, artifact}

  defp root(%Artifact{reused_from_id: id}, scope) do
    case Engine.get_artifact(id, scope: scope) do
      {:ok, %Artifact{forgotten_at: nil} = artifact} -> {:ok, artifact}
      _gone -> :miss
    end
  end

  @doc """
  The recorded types `stage` produces when every one of them is reused by
  key and the stage runs a deterministic executor with no person or check in
  its result; else `[]`.
  """
  @spec reusable_types(Engine.Run.t(), stage_like()) :: [atom()]
  def reusable_types(run, stage) do
    step = {stage.role, Map.get(stage, :pass)}

    with %Pipeline.Stage{} = decl <- Pipeline.stage_at(run, step),
         true <- unattended?(decl),
         %{deterministic?: true} <- Executor.identity(Pipelines.for_run(run), step),
         declarations = recorded(run, decl.produces),
         [_ | _] <- declarations,
         true <- Enum.all?(declarations, &(&1.reuse == :by_key)) do
      Enum.map(declarations, & &1.name)
    else
      _ineligible -> []
    end
  end

  defp unattended?(%Pipeline.Stage{} = decl),
    do: is_nil(decl.gate) and is_nil(decl.asks) and is_nil(decl.opener) and decl.after == []

  defp recorded(run, types) do
    for type <- types,
        {:ok, %Dsl.Artifact{} = declaration} <- [Artifacts.declaration(run, type)],
        Artifacts.recorded?(declaration),
        do: declaration
  end

  defp declaration(_run, nil, _identity), do: throw(:underivable)

  defp declaration(run, %Pipeline.Stage{} = decl, _identity) do
    pipeline = Pipelines.for_run(run)

    produced =
      for type <- decl.produces ++ decl.consumes,
          {:ok, declaration} <- [Artifacts.declaration(run, type)],
          do: Map.delete(declaration, :__spark_metadata__)

    modules =
      [implementation(pipeline, decl) | Enum.flat_map(produced, &hook_modules/1)]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.sort()
      |> Enum.map(&{&1, md5(&1)})

    Digest.bytes(:erlang.term_to_binary({decl, produced, modules}, [:deterministic]))
  end

  defp implementation(pipeline, decl) do
    case Executor.implementation(pipeline, {decl.role, decl.pass}) do
      {:ok, module} -> module
      {:error, _reason} -> nil
    end
  end

  defp hook_modules(%Dsl.Artifact{} = declaration) do
    for {module, function} <- [declaration.extract, declaration.cast, declaration.fingerprint],
        is_atom(module) and is_atom(function),
        do: module
  end

  defp md5(module) do
    case Code.ensure_loaded(module) do
      {:module, _} -> Base.encode16(module.module_info(:md5), case: :lower)
      _missing -> throw(:underivable)
    end
  end

  defp consumed(_run, _stage, nil), do: throw(:underivable)

  defp consumed(run, stage, %Pipeline.Stage{consumes: consumes}) do
    Map.new(consumes, fn type ->
      case Artifacts.declaration(run, type) do
        {:ok, %Dsl.Artifact{stored: :unrecorded} = declaration} ->
          {to_string(type), fingerprint(run, stage, declaration)}

        {:ok, %Dsl.Artifact{}} ->
          {to_string(type), latest(run, type)}

        :error ->
          throw(:underivable)
      end
    end)
  end

  defp latest(%{id: run_id}, type) when is_binary(run_id) do
    case Engine.latest_artifact(run_id, type, authorize?: false) do
      {:ok, %Artifact{key: key}} when is_binary(key) -> key
      {:ok, %Artifact{digest: digest}} -> "digest:" <> digest
      _none -> nil
    end
  end

  defp latest(_run, _type), do: nil

  defp fingerprint(run, stage, %Dsl.Artifact{fingerprint: {module, function}}) do
    case apply(module, function, [run, stage]) do
      {:ok, value} -> value
      {:error, _reason} -> throw(:underivable)
      value -> value
    end
  end

  defp fingerprint(_run, _stage, _declaration), do: throw(:underivable)

  defp profile(_run, _stage, %{executor: :tool}, _profiles), do: nil

  defp profile(run, stage, _identity, profiles) do
    subject = Subjects.for_call(stage.role, Map.get(stage, :pass), :execute)
    context = profiles || Loader.context(run, subject)

    Map.from_struct(
      Profiles.resolve(subject, %{context | attempt: Map.get(stage, :attempt) || 1}).profile
    )
  end
end
