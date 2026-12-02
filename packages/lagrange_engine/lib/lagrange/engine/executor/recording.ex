defmodule Lagrange.Engine.Executor.Recording do
  @moduledoc """
  One executor call's reply and effects, kept under its request key as an
  `:executor_recording` artifact of its run's tenant (`agents/FR-420`,
  `agents/FR-421`, `agents/FR-422`). `put/4` never fails the call it
  records; `fetch/2` reads only the caller's tenant.
  """
  @moduledoc tier: :public
  require Ash.Query
  require Logger

  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Executor.Recording.Secrets
  alias Lagrange.Engine.Executor.Request
  alias Lagrange.Engine.Invocation
  alias Lagrange.Engine.Key
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Workspace

  @type_name :executor_recording
  @served [:lagrange, :engine, :recording, :served]
  @nearest_window 500

  defstruct [:id, :tenant_id, :run_id, :key, header: %{}, reply_lines: [], effects: %{}]

  @type effects :: %{workspace_patch: String.t(), artifact_keys: [String.t()]}
  @type t :: %__MODULE__{
          id: Ash.UUID.t(),
          tenant_id: Ash.UUID.t(),
          run_id: Ash.UUID.t(),
          key: String.t(),
          header: map(),
          reply_lines: [String.t()],
          effects: effects()
        }

  @doc """
  Keeps `lines` and `effects` for `request` under `key`, with the reply
  redacted. Answers `{:error, reason}` on any failure, logged once.
  """
  @spec put(Request.t(), Key.t(), [String.t()], map()) :: {:ok, t()} | {:error, term()}
  def put(%Request{} = request, %Key{} = key, lines, effects) do
    with :ok <- take_failure(),
         {:ok, artifact} <- write(request, key, Secrets.redact(lines), effects) do
      {:ok, from_artifact(artifact)}
    end
  rescue
    error -> unrecorded(request, key, Exception.message(error))
  catch
    kind, reason -> unrecorded(request, key, inspect({kind, reason}))
  else
    {:error, reason} -> unrecorded(request, key, inspect(reason))
    {:ok, recording} -> {:ok, recording}
  end

  @doc "The newest recording under `key` in the scope's tenant, or `{:error, :not_found}`."
  @spec fetch(
          Lagrange.Scope.t() | %{tenant_id: Ash.UUID.t()} | Ash.UUID.t(),
          String.t() | Key.t()
        ) ::
          {:ok, t()} | {:error, :not_found}
  def fetch(scope_or_tenant, key) do
    tenant_id = tenant_of(scope_or_tenant)

    Artifact
    |> Ash.Query.for_read(:for_key, %{key: Key.to_string(key)})
    |> Ash.Query.filter(type == ^recording_type())
    |> Ash.Query.limit(1)
    |> Ash.read(tenant: tenant_id, authorize?: false)
    |> case do
      {:ok, [artifact | _]} -> {:ok, from_artifact(artifact)}
      _miss -> {:error, :not_found}
    end
  end

  @doc "Serves `key` to a replay in `tenant_id`, counted as a read of the recording's tenant."
  @spec serve(Ash.UUID.t(), Key.t(), Ash.UUID.t() | nil) :: {:ok, t()} | {:error, :not_found}
  def serve(tenant_id, %Key{} = key, run_id) do
    with {:ok, recording} <- fetch(tenant_id, key) do
      :telemetry.execute(@served, %{count: 1}, %{
        tenant_id: recording.tenant_id,
        recording_id: recording.id,
        run_id: run_id
      })

      {:ok, recording}
    end
  end

  @doc """
  What a replay miss names (`agents/FR-421/S2`): the missing key, the nearest
  recorded key in the tenant for the same executor and operation, and the
  components the two differ in.
  """
  @spec miss(Ash.UUID.t(), Key.t()) :: %{
          key: String.t(),
          nearest: String.t() | nil,
          differs_in: [atom()]
        }
  def miss(tenant_id, %Key{} = key) do
    wanted = component_digests(key)

    nearest =
      Artifact
      |> Ash.Query.filter(type == ^recording_type() and is_nil(forgotten_at))
      |> Ash.Query.sort(id: :desc)
      |> Ash.Query.limit(@nearest_window)
      |> Ash.read!(tenant: tenant_id, authorize?: false)
      |> Enum.map(&from_artifact/1)
      |> Enum.filter(&same_call?(&1.header, key))
      |> Enum.map(&{&1.key, differing(wanted, &1.header["components"] || %{})})
      |> Enum.min_by(fn {_key, differs} -> length(differs) end, fn -> nil end)

    case nearest do
      {nearest_key, differs} -> %{key: key.digest, nearest: nearest_key, differs_in: differs}
      nil -> %{key: key.digest, nearest: nil, differs_in: Map.keys(wanted) |> Enum.sort()}
    end
  rescue
    _error -> %{key: key.digest, nearest: nil, differs_in: []}
  end

  @doc """
  Plays recorded lines back: the events, each handed to `on_event`, and the
  reply, through `Lagrange.Engine.Harness.fold/1` as the live stream folds them.
  """
  @spec play([String.t()], (term() -> term()) | nil) :: {:ok, map()} | {:error, term()}
  def play(lines, on_event \\ nil) do
    events = Harness.fold(lines)
    if is_function(on_event, 1), do: Enum.each(events, on_event)

    case Wire.reply_text(events) do
      {:ok, text} -> {:ok, %{text: text, events: events}}
      reason -> {:error, reason}
    end
  end

  @doc """
  Applies a served recording's effects to the run's workspace: its patch,
  through `git apply`. A workspace that is absent or refuses the patch is
  logged, never raised.
  """
  @spec apply_effects(t(), String.t() | nil) :: :ok
  def apply_effects(%__MODULE__{effects: %{workspace_patch: patch}} = recording, workspace)
      when is_binary(patch) and patch != "" and is_binary(workspace) do
    file =
      Path.join([
        workspace,
        ".git",
        "lagrange-recording-#{recording.id}-#{System.unique_integer([:positive])}.patch"
      ])

    try do
      with true <- Workspace.exists?(Path.dirname(file)) || {:error, :no_repository},
           :ok <- Workspace.write(file, patch, []),
           {:ok, _out} <- git(workspace, ["apply", "--binary", file]) do
        :ok
      else
        {:error, reason} ->
          Logger.warning(
            "agents: recording #{recording.id} patch did not apply: #{inspect(reason)}"
          )
      end
    after
      Workspace.rm(file)
    end

    :ok
  end

  def apply_effects(%__MODULE__{}, _workspace), do: :ok

  @doc "A tree snapshot of `workspace` for a later `patch/3`, or `nil` when it is not a git tree."
  @spec snapshot(String.t() | nil) :: String.t() | nil
  def snapshot(workspace) when is_binary(workspace) do
    if Workspace.exists?(Path.join(workspace, ".git")), do: snapshot_tree(workspace)
  end

  def snapshot(_workspace), do: nil

  @doc "The binary diff between two snapshots of `workspace`, `\"\"` when either is missing."
  @spec patch(String.t() | nil, String.t() | nil, String.t() | nil) :: String.t()
  def patch(workspace, before, after_tree)
      when is_binary(workspace) and is_binary(before) and is_binary(after_tree) do
    case git(workspace, ["diff", "--binary", before, after_tree]) do
      {:ok, diff} -> diff
      {:error, _reason} -> ""
    end
  end

  def patch(_workspace, _before, _after), do: ""

  @doc "The calls of `run_id` a replay served from another tenant's recordings (`agents/FR-422/S2`)."
  @spec reads_by_tenant(Ash.UUID.t(), keyword()) :: non_neg_integer()
  def reads_by_tenant(tenant_id, during: run_id) do
    recording_ids =
      Invocation
      |> Ash.Query.filter(run_id == ^run_id and not is_nil(recording_id))
      |> Ash.Query.select([:recording_id])
      |> Ash.read!(authorize?: false)
      |> Enum.map(& &1.recording_id)

    Artifact
    |> Ash.Query.filter(id in ^recording_ids and type == ^recording_type())
    |> Ash.read!(tenant: tenant_id, authorize?: false)
    |> length()
  end

  @doc "Exports a finished `record` replay's recordings; see `Recording.Export`."
  @spec export(Lagrange.Engine.Evals.Replay.t(), keyword()) ::
          {:ok, [String.t()]} | {:error, term()}
  defdelegate export(replay, opts), to: Lagrange.Engine.Executor.Recording.Export

  @doc "Replays a set's exported fixtures offline; see `Recording.Fixtures`."
  @spec replay_fixtures(String.t(), keyword()) :: {:ok, map()} | {:error, [map()]}
  defdelegate replay_fixtures(set_dir, opts \\ []),
    to: Lagrange.Engine.Executor.Recording.Fixtures,
    as: :replay

  @doc "Keeps an exported recording (`export/2`'s file form) for `run` under its header's key."
  @spec import(Lagrange.Engine.Run.t(), map()) :: {:ok, t()} | {:error, term()}
  def import(%{id: run_id, tenant_id: tenant_id}, %{"header" => %{"key" => key}} = file) do
    content = Map.take(file, ["header", "lines", "effects"])

    Artifact
    |> Ash.Changeset.for_create(
      :record,
      %{
        run_id: run_id,
        stage_id: nil,
        type: @type_name,
        storage: :inline,
        content: content,
        digest: Lagrange.Engine.Digest.canonical(content),
        key: key
      },
      tenant: tenant_id,
      authorize?: false
    )
    |> Ash.create()
    |> case do
      {:ok, artifact} -> {:ok, from_artifact(artifact)}
      error -> error
    end
  end

  @doc "Makes the next `put/4` fail with `reason`, as a full store would."
  @spec fail_next_put(term()) :: :ok
  def fail_next_put(reason) do
    Application.put_env(:lagrange_engine, __MODULE__, fail_next: reason)
  end

  @doc "Every recording a run kept, oldest first."
  @spec for_run(Ash.UUID.t(), Ash.UUID.t()) :: [t()]
  def for_run(tenant_id, run_id) do
    Artifact
    |> Ash.Query.filter(run_id == ^run_id and type == ^recording_type())
    |> Ash.Query.sort(id: :asc)
    |> Ash.read!(tenant: tenant_id, authorize?: false)
    |> Enum.map(&from_artifact/1)
  end

  @doc "The version `executor_id`'s recordings imported for the run were made under, or `nil`."
  @spec imported_version(Ash.UUID.t(), Ash.UUID.t(), atom()) :: String.t() | nil
  def imported_version(tenant_id, run_id, executor_id) do
    executor = to_string(executor_id)

    tenant_id
    |> for_run(run_id)
    |> Enum.find_value(fn %{header: header} ->
      header["executor"] == executor && header["version"]
    end)
  end

  defp recording_type, do: @type_name

  defp git(workspace, args, env \\ []),
    do: Workspace.git(workspace, args, Workspace.pinned(workspace) ++ env)

  defp snapshot_tree(workspace) do
    index =
      Path.join([workspace, ".git", "lagrange-snapshot-#{System.unique_integer([:positive])}"])

    env = [{"GIT_INDEX_FILE", index}]

    try do
      with {:ok, _out} <- git(workspace, ["add", "-A"], env),
           {:ok, tree} <- git(workspace, ["write-tree"], env) do
        String.trim(tree)
      else
        {:error, _reason} -> nil
      end
    after
      Workspace.rm(index)
    end
  end

  defp take_failure do
    case Lagrange.Config.get_env(:lagrange_engine, __MODULE__, [])[:fail_next] do
      nil ->
        :ok

      reason ->
        Application.delete_env(:lagrange_engine, __MODULE__)
        {:error, reason}
    end
  end

  defp write(request, key, lines, effects) do
    content = %{
      "header" => header(request, key),
      "lines" => lines,
      "effects" => %{
        "workspace_patch" => Map.get(effects, :workspace_patch, ""),
        "artifact_keys" => Map.get(effects, :artifact_keys, [])
      }
    }

    Artifact
    |> Ash.Changeset.for_create(
      :record,
      %{
        run_id: request.run_id,
        stage_id: nil,
        type: @type_name,
        storage: :inline,
        content: content,
        digest: Lagrange.Engine.Digest.canonical(content),
        key: key.digest
      },
      tenant: request.tenant_id,
      authorize?: false
    )
    |> Ash.create()
  end

  defp header(request, key) do
    %{
      "key" => key.digest,
      "executor" => to_string(request.executor_id),
      "version" => request.version,
      "operation" => to_string(request.operation),
      "ordinal" => request.ordinal,
      "components" => component_digests(key)
    }
  end

  defp component_digests(%Key{components: components}) do
    Map.new(components, fn {name, value} ->
      {to_string(name), Key.derive(%{name => value}).digest}
    end)
  end

  defp differing(wanted, recorded) do
    (Map.keys(wanted) ++ Map.keys(recorded))
    |> Enum.uniq()
    |> Enum.reject(&(Map.get(wanted, &1) == Map.get(recorded, &1)))
    |> Enum.map(&String.to_existing_atom/1)
    |> Enum.sort()
  end

  defp same_call?(header, %Key{components: components}) do
    header["executor"] == to_string(components[:executor]) and
      header["operation"] == to_string(components[:call])
  end

  defp from_artifact(%Artifact{} = artifact) do
    content = artifact.content || %{}
    effects = content["effects"] || %{}

    %__MODULE__{
      id: artifact.id,
      tenant_id: artifact.tenant_id,
      run_id: artifact.run_id,
      key: artifact.key,
      header: content["header"] || %{},
      reply_lines: content["lines"] || [],
      effects: %{
        workspace_patch: effects["workspace_patch"] || "",
        artifact_keys: effects["artifact_keys"] || []
      }
    }
  end

  defp tenant_of(tenant_id) when is_binary(tenant_id), do: tenant_id
  defp tenant_of(%Lagrange.Scope{tenant: %{id: tenant_id}}), do: tenant_id
  defp tenant_of(%{tenant_id: tenant_id}), do: tenant_id

  defp unrecorded(request, key, why) do
    Logger.warning("agents: call #{key.digest} of run #{request.run_id} was not recorded: #{why}")

    {:error, :unrecorded}
  end
end
