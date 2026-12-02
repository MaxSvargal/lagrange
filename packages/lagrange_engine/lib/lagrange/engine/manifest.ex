defmodule Lagrange.Engine.Manifest do
  @moduledoc """
  What a stage ran with (`agents/FR-290`).

  A stage's manifest is a map keyed by call (`"plan"`, `"execute"`,
  `"repair"`). Each entry is built by the pure `build/3` on the harness's
  `init` line, the one point that knows together what was asked for (the
  launch), what the child says it is (the `init` line) and which stage this
  is.

  The **digest** (`digest/1`) is `Lagrange.Engine.Digest.canonical/1` over every
  call's configured fields. Session ids, timestamps and the attempt number are
  left out (`@volatile`), so a retry with the same configuration groups with
  its first attempt; the effort rung goes with them, because the rung is the
  attempt read through the effort table and the effort it chose is digested.

  A launch that carries its resolved profile (`Lagrange.Engine.Profiles.Resolved`)
  adds the subject, tier, fallback tier and provider it resolved to, which
  are digested, and the `provenance` of every field and whether the
  `registry` was read (`agents/FR-277`, `agents/FR-275/S3`), which are not:
  two stages that ran with the same settings by different routes compare as
  one configuration.

  `record/2` is the writer and never fails the stage: it rescues and
  logs, and a stage it could not write to simply has no manifest.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Digest
  alias Lagrange.Engine.Changes.ReplaceNul
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Models

  # The fields that name an occasion rather than a configuration.
  @volatile ~w(attempt effort_rung session_id recorded_at provenance registry)

  @typedoc "One call's entry, string-keyed as it is stored."
  @type entry :: %{String.t() => term()}

  @typedoc """
  What the launch knew: the call, the options the driver was given, and the
  rung of the role's effort table the effort was taken from (`nil` when the
  table had none for the role).
  """
  @type launch :: %{
          required(:call) => atom() | String.t(),
          required(:opts) => keyword(),
          optional(:effort_rung) => pos_integer() | nil,
          optional(:resolved) => Lagrange.Engine.Profiles.Resolved.t()
        }

  @doc "The fields `digest/1` leaves out."
  @spec volatile() :: [String.t()]
  def volatile, do: @volatile

  @doc """
  One call's manifest entry, from the stage, the launch and the `init` line.

  Pure: reads nothing but its arguments, configuration and the prompt
  text its instruction digest covers.
  """
  @spec build(Context.t(), launch(), map() | struct() | nil) :: entry()
  def build(%Context{stage: stage} = context, %{call: call, opts: opts} = launch, init) do
    selection = selection(opts)
    init_raw = if init, do: Wire.raw(init), else: %{}

    %{
      "role" => to_string(stage.role),
      "call" => to_string(call),
      "attempt" => stage.attempt,
      "model" => selection.model,
      "fallback_model" => selection.fallback_model,
      "reported_model" => Wire.model_ref(init_raw, nil),
      "effort" => selection.effort && to_string(selection.effort),
      "effort_rung" => Map.get(launch, :effort_rung),
      "max_turns" => max_turns(opts),
      "tools" => tools(opts),
      "platform_tools" => platform_tools(context, opts),
      "instruction_digest" => instruction_digest(context, call),
      "harness_version" => harness_version(init_raw),
      "session_id" => Wire.session_id(init_raw),
      "recorded_at" => DateTime.to_iso8601(Lagrange.Engine.Clock.now())
    }
    |> Map.merge(profile(Map.get(launch, :resolved)))
    |> Map.merge(Lagrange.Engine.Prompt.Selected.manifest(context.prompt))
  end

  # What the profile resolved and where each field came from. A launch with
  # no profile (a test's, a stub's) records neither.
  defp profile(%Lagrange.Engine.Profiles.Resolved{} = resolved) do
    values = Lagrange.Engine.Profiles.values_json(resolved)

    %{
      "subject" => values["subject"],
      "tier" => values["tier"],
      "fallback_tier" => values["fallback_tier"],
      "provider" => values["provider"],
      "provenance" => Lagrange.Engine.Profiles.provenance_json(resolved),
      "registry" => Atom.to_string(resolved.registry)
    }
  end

  defp profile(_none), do: %{}

  @doc """
  The digest over every call's configured fields of a manifest keyed by call.
  """
  @spec digest(%{optional(String.t() | atom()) => entry()}) :: String.t()
  def digest(manifest) when is_map(manifest) do
    manifest
    |> Map.new(fn {call, entry} -> {to_string(call), configured(entry)} end)
    |> Digest.canonical()
  end

  defp configured(entry) when is_map(entry),
    do: entry |> Map.new(fn {k, v} -> {to_string(k), v} end) |> Map.drop(@volatile)

  @doc """
  Records one call's entry on the stage, beside any other call's, with the
  digest over them all. Never raises and never fails the stage: a write that
  cannot be made is logged, and the stage runs on without a manifest.
  """
  @spec record(Context.t(), entry()) :: :ok
  def record(%Context{stage: stage, scope: scope}, entry) do
    :ok = trace(entry)

    # Read again: the context's stage predates the stage's earlier calls, and
    # their entries are kept beside this one.
    with {:ok, current} <- Lagrange.Engine.get_stage(stage.id, scope: scope),
         manifest = ReplaceNul.replace(Map.put(current.manifest || %{}, entry["call"], entry)),
         {:ok, _stage} <-
           Lagrange.Engine.record_manifest(current, manifest, digest(manifest), scope: scope) do
      Lagrange.Tracing.set_attributes(%{"lagrange.manifest_digest" => digest(manifest)})
    else
      {:error, reason} -> warn(stage, inspect(reason))
    end
  rescue
    error -> warn(stage, Exception.message(error))
  catch
    kind, reason -> warn(stage, "#{inspect(kind)} #{inspect(reason)}")
  end

  # The OpenTelemetry GenAI attributes of the call's span
  # (`lagrange.model.delegated_cli`, the process this runs in), and the prompt
  # version. `Lagrange.Tracing.Egress` allows each by name; no prompt, no tenant.
  defp trace(entry) do
    %{
      "gen_ai.operation.name" => "invoke_agent",
      "gen_ai.agent.name" => entry["role"],
      "gen_ai.request.model" => entry["model"],
      "gen_ai.response.model" => entry["reported_model"],
      "lagrange.prompt_version" => entry["instruction_digest"]
    }
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
    |> Lagrange.Tracing.set_attributes()
  end

  defp warn(stage, why) do
    Logger.warning("agents: stage #{stage.id} could not record its manifest: " <> why)
    :ok
  end

  # ⚠️ `Models.selection/1` raises on an alias. The launch refuses that on
  # its own; the manifest records what it was given rather than fail on it.
  defp selection(opts) do
    Models.selection(opts)
  rescue
    ArgumentError ->
      %{
        model: opts[:model] && to_string(opts[:model]),
        effort: opts[:effort],
        fallback_model: opts[:fallback_model] && to_string(opts[:fallback_model])
      }
  end

  defp max_turns(opts) do
    case Keyword.get_lazy(opts, :max_turns, fn -> args_default(:max_turns) end) do
      n when is_integer(n) and n > 0 -> n
      _none -> "none"
    end
  end

  defp tools(opts) do
    case Keyword.get_lazy(opts, :tools, fn -> args_default(:tools) || "default" end) do
      list when is_list(list) -> Enum.map(list, &to_string/1)
      other -> to_string(other)
    end
  end

  # The platform's own server names, never the URL: the URL carries the
  # grant's token.
  defp platform_tools(%Context{tools: token}, opts) do
    servers =
      case opts[:mcp_config] do
        %{"mcpServers" => servers} when is_map(servers) -> Map.keys(servers)
        _none -> []
      end

    granted = if is_binary(token), do: [Lagrange.Config.product_slug()], else: []
    declared = for module <- opts[:mcp_servers] || [], do: module.name()
    (servers ++ granted) |> Enum.uniq() |> Kernel.--(declared) |> Enum.sort()
  end

  defp instruction_digest(%Context{stage: stage, prompt: prompt}, call),
    do: Lagrange.Engine.Prompt.digest(stage.role, call, prompt)

  defp harness_version(init_raw) do
    case Harness.reported_version(init_raw) do
      :unknown -> nil
      version -> version
    end
  end

  defp args_default(key), do: Keyword.get(Models.launch_defaults(), key)
end
