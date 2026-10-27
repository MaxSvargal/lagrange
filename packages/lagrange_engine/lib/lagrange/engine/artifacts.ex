defmodule Lagrange.Engine.Artifacts do
  @moduledoc """
  Records the artifacts a stage or gate produced, as its pipeline declares
  them, and names the ones a successor consumes (`engine/FR-401`,
  `agents/FR-439`).
  """
  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Pipeline
  alias Lagrange.Engine.Pipeline.Dsl
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines

  @engine Lagrange.Engine.Declaration
  @large_bytes 64 * 1024

  @type source :: Engine.Stage.t() | Engine.Gate.t() | Engine.Run.t()

  @doc "The artifact types the engine itself declares."
  @spec engine_types() :: [atom()]
  def engine_types, do: Enum.map(Info.artifacts(@engine), & &1.name)

  @doc "The declaration of `type`: the run's pipeline first, then the engine's."
  @spec declaration(Pipelines.pipeline(), atom()) :: {:ok, Dsl.Artifact.t()} | :error
  def declaration(run, type) do
    with :error <- pipeline_artifact(run, type) do
      Info.artifact(@engine, type)
    end
  end

  @doc "Every type `run` may record: its pipeline's, then the engine's."
  @spec declared_types(Pipelines.pipeline()) :: [atom()]
  def declared_types(run),
    do: Enum.uniq(Enum.map(pipeline_artifacts(run), & &1.name) ++ engine_types())

  @doc """
  Records `content` as the run's newest `type` artifact, inside the caller's
  transaction, without the type's extract hook: the content is the value. A
  `{:record, _}` type takes `%{"id" => id, "digest" => digest}`.
  """
  @spec record_content(Engine.Run.t(), atom(), map()) :: {:ok, Artifact.t()} | {:error, term()}
  def record_content(run, type, content) do
    with {:ok, declaration} <- declared(run, type),
         {:ok, value} <- cast(declaration, record_value(declaration, content)),
         {:ok, attrs, id} <- envelope(run, declaration, value),
         {:ok, artifact} <- write(run, run, declaration, attrs, id, authorize?: false) do
      if run.state not in Engine.Run.terminal_states(), do: announce(artifact)
      {:ok, artifact}
    end
  rescue
    error -> {:error, error}
  end

  defp declared(run, type) do
    case declaration(run, type) do
      {:ok, declaration} -> {:ok, declaration}
      :error -> {:error, {:undeclared_artifact, type}}
    end
  end

  defp record_value(%Dsl.Artifact{stored: {:record, _resource}}, content) do
    {content["id"] || content[:id], content["digest"] || content[:digest]}
  end

  defp record_value(_declaration, content), do: content

  defp pipeline_artifact(run, type) do
    case Pipelines.fetch(run) do
      {:ok, module} -> Info.artifact(module, type)
      :error -> :error
    end
  end

  @doc "The types `source` produces: its stage row's `produces`, or its gate kind's."
  @spec produced(Pipelines.pipeline(), source()) :: [atom()]
  def produced(run, %Engine.Stage{} = stage) do
    case Pipeline.stage_at(run, stage) do
      %Pipeline.Stage{produces: produces} -> produces
      nil -> []
    end
  end

  def produced(run, %Engine.Gate{kind: kind}) do
    gates =
      case Pipelines.fetch(run) do
        {:ok, module} -> Info.gates(module) ++ Info.gates(@engine)
        :error -> Info.gates(@engine)
      end

    case Enum.find(gates, &(&1.name == kind)) do
      %Dsl.Gate{produces: produces} -> produces
      nil -> []
    end
  end

  @doc """
  Records every type `source` produced that is recorded and not durable,
  after its transaction committed. A fault is logged and emitted as
  `[:lagrange, :engine, :artifact, :record_failed]`, never raised: it always
  answers `:ok`.
  """
  @spec record_produced(Engine.Run.t(), source(), Lagrange.Scope.t() | nil) :: :ok
  def record_produced(run, source, scope) do
    for type <- produced(run, source),
        {:ok, declaration} <- [declaration(run, type)],
        recorded?(declaration),
        not declaration.durable do
      observe(source, type, fn -> record(run, source, declaration, write_opts(scope)) end)
    end

    :ok
  rescue
    error ->
      Logger.error("artifact recording failed: #{Exception.message(error)}")
      :ok
  end

  @doc """
  Records the types the run's pipeline declares `supplied`, from the admitted
  run, with no stage. Faults are logged and emitted as for `record_produced/3`.
  """
  @spec record_supplied(Engine.Run.t(), Lagrange.Scope.t() | nil) :: :ok
  def record_supplied(run, scope) do
    for %Dsl.Artifact{supplied: true} = declaration <- pipeline_artifacts(run),
        recorded?(declaration) do
      observe(run, declaration.name, fn ->
        record(run, run, declaration, write_opts(scope))
      end)
    end

    :ok
  rescue
    error ->
      Logger.error("artifact recording failed: #{Exception.message(error)}")
      :ok
  end

  defp pipeline_artifacts(run) do
    case Pipelines.fetch(run) do
      {:ok, module} -> Info.artifacts(module)
      :error -> []
    end
  end

  @doc """
  Records one durable type `source` produced, inside the caller's
  transaction; raises on any fault so the producing action fails with it.
  """
  @spec record!(Engine.Run.t(), source(), atom()) :: Artifact.t() | :none
  def record!(run, source, type) do
    case record_durable(run, source, type) do
      {:ok, result} -> result
      {:error, reason} -> raise ArgumentError, "artifact #{inspect(type)}: #{inspect(reason)}"
    end
  end

  @doc "`record!/3` answering `{:error, reason}` instead of raising."
  @spec record_durable(Engine.Run.t(), source(), atom()) ::
          {:ok, Artifact.t() | :none} | {:error, term()}
  def record_durable(run, source, type) do
    case declaration(run, type) do
      {:ok, declaration} -> record(run, source, declaration, authorize?: false)
      :error -> {:error, {:undeclared_artifact, type}}
    end
  rescue
    error -> {:error, error}
  end

  @doc """
  Records the durable types a finishing stage holds: the engine's for any
  outcome, its row's own for `:ok`. Answers the first fault.
  """
  @spec record_finished(Engine.Run.t(), Engine.Stage.t()) :: :ok | {:error, term()}
  def record_finished(run, %Engine.Stage{} = stage) do
    own =
      if stage.outcome == :ok,
        do:
          for(
            type <- produced(run, stage),
            {:ok, %Dsl.Artifact{durable: true} = declaration} <- [declaration(run, type)],
            recorded?(declaration),
            do: type
          ),
        else: []

    record_types(run, stage, engine_types() ++ own)
  end

  defp record_types(run, stage, types) do
    Enum.reduce_while(types, :ok, fn type, :ok ->
      case record_durable(run, stage, type) do
        {:ok, _result} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, {type, reason}}}
      end
    end)
  end

  @doc "Records the engine's durable types a finishing stage holds. Answers the first fault."
  @spec record_engine(Engine.Run.t(), Engine.Stage.t()) :: :ok | {:error, term()}
  def record_engine(run, %Engine.Stage{} = stage), do: record_types(run, stage, engine_types())

  @doc "The run's newest artifact of `type`, or `nil` when it has none (`engine/FR-435`)."
  @spec latest(Engine.Run.t(), atom(), keyword()) :: Artifact.t() | nil
  def latest(%Engine.Run{id: run_id}, type, opts \\ []) do
    case Engine.latest_artifact(run_id, type, opts) do
      {:ok, %Artifact{} = artifact} -> artifact
      _none -> nil
    end
  end

  @doc """
  The newest recorded artifact of each type `row` consumes, as
  `%{"type" => id}`; types never recorded are left out.
  """
  @spec consumed(Engine.Run.t(), Pipeline.Stage.t() | nil) :: %{String.t() => String.t()}
  def consumed(_run, nil), do: %{}

  def consumed(run, %Pipeline.Stage{consumes: consumes}) do
    for type <- consumes,
        {:ok, %Artifact{id: id}} <- [Engine.latest_artifact(run.id, type, authorize?: false)],
        into: %{},
        do: {to_string(type), id}
  end

  @doc """
  The lines that differ between two artifacts of one type: the type's own
  `diff` when declared, else canonical JSON compared line by line.
  """
  @spec diff(Artifact.t(), Artifact.t(), Pipelines.pipeline() | nil) :: [
          {:context | :added | :removed, String.t()}
        ]
  def diff(%Artifact{} = left, %Artifact{} = right, run \\ nil) do
    case declaration_or_none(run, left.type) do
      %Dsl.Artifact{diff: {module, function}} -> apply(module, function, [left, right])
      _none -> default_diff(left, right)
    end
  end

  defp default_diff(left, right) do
    left
    |> lines()
    |> List.myers_difference(lines(right))
    |> Enum.flat_map(fn
      {:eq, lines} -> Enum.map(lines, &{:context, &1})
      {:del, lines} -> Enum.map(lines, &{:removed, &1})
      {:ins, lines} -> Enum.map(lines, &{:added, &1})
    end)
  end

  defp lines(%Artifact{content: content}) when is_map(content),
    do: content |> sorted() |> Jason.encode!(pretty: true) |> String.split("\n")

  defp lines(%Artifact{ref: ref, digest: digest}), do: Enum.reject([ref, digest], &is_nil/1)

  defp sorted(map) when is_map(map) and not is_struct(map) do
    map
    |> Enum.map(fn {key, value} -> {to_string(key), sorted(value)} end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Jason.OrderedObject.new()
  end

  defp sorted(list) when is_list(list), do: Enum.map(list, &sorted/1)
  defp sorted(other), do: other

  @doc """
  What `artifact` holds: its inline content, its object's bytes or its
  record's id. A fault answers `{:error, reason}`, never raises.
  """
  @spec read(Artifact.t()) :: {:ok, term()} | {:error, term()}
  def read(%Artifact{storage: :inline, content: content}), do: {:ok, content}
  def read(%Artifact{storage: :record, ref: ref}), do: {:ok, ref}

  def read(%Artifact{storage: :object, ref: ref}) when is_binary(ref) do
    Lagrange.Engine.Store.get(ref)
  rescue
    error -> {:error, error}
  end

  def read(%Artifact{}), do: {:error, :no_content}

  @doc "`:ok` when `artifact`'s content can be read, asking the store for an object's head only."
  @spec held(Artifact.t()) :: :ok | {:error, term()}
  def held(%Artifact{storage: storage}) when storage in [:inline, :record], do: :ok

  def held(%Artifact{storage: :object, ref: ref}) when is_binary(ref) do
    with {:ok, _head} <- Lagrange.Engine.Store.head(ref), do: :ok
  rescue
    error -> {:error, error}
  end

  def held(%Artifact{}), do: {:error, :no_content}

  @doc """
  Streams an `:object` artifact's bytes into `into` (a file stream, a hashing
  collector, a chunked response) and answers the collected result.
  """
  @spec stream_object(Artifact.t(), Collectable.t(), keyword()) ::
          {:ok, term()} | {:error, term()}
  def stream_object(%Artifact{storage: :object, ref: ref}, into, opts \\ []) when is_binary(ref),
    do: Lagrange.Engine.Store.stream_to(ref, into, opts)

  @doc """
  Writes an `:object` artifact's value to the store under a new id for
  `owner`'s tenant, streaming it in parts, and answers the artifact's
  storage attributes with that id. The value is bytes, an enumerable of
  binaries (a `File.stream!/2`), or either paired with its media type.
  """
  @spec put_object(%{tenant_id: term()}, term()) ::
          {:ok, map(), Ecto.UUID.t()} | {:error, term()}
  def put_object(%{tenant_id: _} = owner, {media_type, source})
      when is_binary(media_type) and (is_binary(source) or is_list(source) or is_struct(source)),
      do: put_object(owner, media_type, source)

  def put_object(%{tenant_id: _} = owner, source)
      when is_binary(source) or is_list(source) or is_struct(source),
      do: put_object(owner, "application/octet-stream", source)

  def put_object(_owner, value), do: {:error, {:not_object_bytes, value}}

  defp put_object(%{tenant_id: tenant_id}, media_type, source) do
    id = Ash.UUIDv7.generate()
    key = Lagrange.Engine.Store.artifact_key(%{tenant_id: tenant_id, id: id})
    ref = make_ref()

    with :ok <-
           Lagrange.Engine.Store.put_stream(key, measured(source, ref), media_type, kind: :artifact),
         {:ok, byte_size, digest} <- measurement(ref) do
      {:ok,
       %{
         storage: :object,
         ref: key,
         media_type: media_type,
         byte_size: byte_size,
         digest: digest
       }, id}
    end
  end

  defp measured(bytes, ref) when is_binary(bytes), do: measured([bytes], ref)

  defp measured(source, ref) do
    Stream.transform(
      source,
      fn -> {Digest.bytes_init(), 0} end,
      fn chunk, {hash, size} ->
        {[chunk], {Digest.bytes_update(hash, chunk), size + byte_size(chunk)}}
      end,
      fn {hash, size} = acc ->
        send(self(), {ref, size, Digest.bytes_final(hash)})
        {[], acc}
      end,
      fn _acc -> :ok end
    )
  end

  defp measurement(ref) do
    receive do
      {^ref, size, digest} -> {:ok, size, digest}
    after
      0 -> {:error, :object_not_measured}
    end
  end

  @doc "The short line a person reads for `artifact`: its type's `preview`, else `nil`."
  @spec preview(Artifact.t(), Pipelines.pipeline() | nil) :: String.t() | nil
  def preview(%Artifact{} = artifact, run \\ nil) do
    case declaration_or_none(run, artifact.type) do
      %Dsl.Artifact{preview: {module, function}} -> apply(module, function, [artifact])
      _none -> nil
    end
  end

  @doc "The label of `type`, as its declaration words it."
  @spec label(atom(), Pipelines.pipeline() | nil) :: String.t()
  def label(type, run \\ nil) do
    case declaration_or_none(run, type) do
      %Dsl.Artifact{label: label} when is_binary(label) -> label
      _none -> type |> to_string() |> String.replace("_", " ")
    end
  end

  defp declaration_or_none(run, type) do
    case declaration(run, type) do
      {:ok, declaration} ->
        declaration

      :error ->
        Enum.find_value(Pipelines.declared(), fn module ->
          case Info.artifact(module, type) do
            {:ok, declaration} -> declaration
            :error -> nil
          end
        end)
    end
  end

  @doc "Whether a type of `declaration` is recorded: stored, with an extract hook."
  @spec recorded?(Dsl.Artifact.t()) :: boolean()
  def recorded?(%Dsl.Artifact{stored: :unrecorded}), do: false

  def recorded?(%Dsl.Artifact{extract: {module, function}})
      when is_atom(module) and is_atom(function), do: true

  def recorded?(_declaration), do: false

  defp write_opts(nil), do: [authorize?: false]
  defp write_opts(scope), do: [scope: scope]

  defp observe(source, type, fun) do
    metadata = metadata(source, type)

    case fun.() do
      {:ok, :none} ->
        :ok

      {:ok, _artifact} ->
        :telemetry.execute([:lagrange, :engine, :artifact, :recorded], %{count: 1}, metadata)

      {:error, reason} ->
        failed(metadata, reason)
    end
  rescue
    error -> failed(metadata(source, type), error)
  catch
    kind, reason -> failed(metadata(source, type), {kind, reason})
  end

  defp failed(metadata, reason) do
    Logger.warning(
      "artifact #{inspect(metadata.type)} was not recorded: #{inspect(reason)}",
      Map.to_list(metadata)
    )

    :telemetry.execute([:lagrange, :engine, :artifact, :record_failed], %{count: 1}, metadata)
  end

  defp metadata(%Engine.Stage{id: id}, type), do: %{stage_id: id, gate_id: nil, type: type}
  defp metadata(%Engine.Gate{id: id}, type), do: %{stage_id: nil, gate_id: id, type: type}
  defp metadata(%Engine.Run{}, type), do: %{stage_id: nil, gate_id: nil, type: type}

  defp record(run, source, %Dsl.Artifact{extract: {module, function}} = declaration, opts) do
    case apply(module, function, [run, source]) do
      :none ->
        {:ok, :none}

      {:ok, value} ->
        with {:ok, value} <- cast(declaration, value),
             {:ok, attrs, id} <- envelope(run, declaration, value),
             {:ok, artifact} <- write(run, source, declaration, attrs, id, opts) do
          if run.state not in Engine.Run.terminal_states(), do: announce(artifact)
          {:ok, artifact}
        end

      {:error, reason} ->
        {:error, reason}

      other ->
        {:error, {:unexpected_extract_result, other}}
    end
  end

  defp record(_run, _source, declaration, _opts),
    do: {:error, {:not_recorded, declaration.name}}

  @doc false
  @spec announce(Artifact.t()) :: :ok
  def announce(%Artifact{} = artifact) do
    case Engine.emit_run_event(
           %{
             run_id: artifact.run_id,
             kind: :artifact_recorded,
             stage_id: artifact.stage_id,
             payload: %{artifact_id: artifact.id, type: artifact.type}
           },
           authorize?: false
         ) do
      {:ok, _event} ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "artifact #{artifact.id} was recorded but not announced: #{inspect(reason)}"
        )
    end
  end

  defp cast(%Dsl.Artifact{cast: {module, function}}, value) do
    case apply(module, function, [value]) do
      {:ok, cast} -> {:ok, cast}
      {:error, reason} -> {:error, reason}
      cast -> {:ok, cast}
    end
  end

  defp cast(_declaration, value), do: {:ok, value}

  defp envelope(_run, %Dsl.Artifact{stored: :inline} = declaration, value) when is_map(value) do
    size = value |> Jason.encode!() |> byte_size()
    warn_large(declaration, size)

    {:ok,
     %{
       storage: :inline,
       content: value,
       media_type: "application/json",
       byte_size: size,
       digest: Engine.Digest.canonical(value)
     }, nil}
  end

  defp envelope(run, %Dsl.Artifact{stored: :object}, value), do: put_object(run, value)

  defp envelope(_run, %Dsl.Artifact{stored: {:record, _resource}}, {id, digest})
       when is_binary(digest) do
    {:ok, %{storage: :record, ref: to_string(id), digest: digest}, nil}
  end

  defp envelope(_run, declaration, value),
    do: {:error, {:unexpected_value, declaration.name, declaration.stored, value}}

  defp warn_large(declaration, size) when size > @large_bytes do
    Logger.warning(
      "artifact #{inspect(declaration.name)} holds #{size} bytes inline; declare it :object"
    )
  end

  defp warn_large(_declaration, _size), do: :ok

  defp write(run, source, declaration, attrs, id, opts) do
    attrs =
      Map.merge(attrs, %{
        run_id: run.id,
        stage_id: stage_id(source),
        type: declaration.name,
        key: key(source, declaration, attrs.digest)
      })

    Artifact
    |> Ash.Changeset.for_create(:record, attrs, opts)
    |> then(fn changeset ->
      if id, do: Ash.Changeset.force_change_attribute(changeset, :id, id), else: changeset
    end)
    |> Ash.create(opts)
  end

  @doc "The key an artifact of `declaration` from `source` is recorded under, or `nil`."
  @spec key(source(), Dsl.Artifact.t(), String.t()) :: String.t() | nil
  def key(%Engine.Stage{key: stage_key}, %Dsl.Artifact{} = declaration, digest)
      when is_binary(stage_key) do
    reuse = if declaration.reuse == :by_key, do: :by_key, else: {:never, digest}
    stage_key |> Engine.Key.artifact(declaration.name, reuse) |> Engine.Key.to_string()
  end

  def key(_source, _declaration, _digest), do: nil

  defp stage_id(%Engine.Stage{id: id}), do: id
  defp stage_id(_gate_or_run), do: nil
end
