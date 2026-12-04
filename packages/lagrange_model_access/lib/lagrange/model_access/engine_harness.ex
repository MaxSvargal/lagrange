defmodule Lagrange.ModelAccess.EngineHarness do
  @moduledoc """
  `Lagrange.Engine.Harness` over the agent CLI (`engine/FR-441`): each callback
  translates between the engine's values and `Lagrange.ModelAccess.Cli`'s.
  Credentials stay on this side, read by `Cli.Invoke` at launch.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Engine.Harness

  alias Lagrange.Engine.Harness.Event
  alias Lagrange.Engine.Harness.Spec
  alias Lagrange.ModelAccess.Api.TenantKey
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.ModelAccess.Cli.Egress
  alias Lagrange.ModelAccess.Cli.Events
  alias Lagrange.ModelAccess.Cli.Fold
  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.Cli.Provenance

  defmodule Offline do
    @moduledoc "A delegated driver that refuses every launch: a replay that reaches it went to the network."
    @behaviour Lagrange.ModelAccess.Cli.Driver

    @impl true
    def invoke(_prompt, _paths, _opts),
      do: raise("a golden set replay launched the model; its recordings are incomplete")
  end

  @impl true
  def start(%Spec{} = spec) do
    paths = %{storage_path: spec.storage_path, cwd: spec.workspace}

    case Invoke.invoke_metered(Invoke.driver(), spec.prompt, paths, spec.opts, spec.attribution) do
      {:ok, %{events: events}} -> {:ok, Enum.map(events, &event/1)}
      {:interrupted, reason, _events} -> {:error, {:interrupted, reason}}
      {_refused_or_error, reason} -> {:error, reason}
    end
  end

  @impl true
  def driver, do: Invoke.driver()

  @impl true
  def offline_driver, do: Offline

  @impl true
  defdelegate invoke_metered(driver, prompt, invocation, opts, attribution), to: Invoke

  @impl true
  defdelegate put_stage(opts, stage), to: Invoke

  @impl true
  def confine_egress(opts) do
    server = Keyword.get(Invoke.config(), :egress_server, Egress.server())

    case Egress.port(server) do
      nil -> :unavailable
      _port -> {:ok, Egress.confine(opts, server)}
    end
  end

  @impl true
  defdelegate escalation_ms(), to: Cli

  @impl true
  defdelegate interrupt(pid), to: Cli

  @impl true
  defdelegate flush_interrupts(), to: Cli

  @impl true
  def tenant_funded?(tenant_ref), do: TenantKey.funded?(tenant_ref)

  @impl true
  def command, do: Provenance.command()

  @impl true
  def commands, do: [Provenance.command(), Lagrange.ModelAccess.Cli.Codex.command()]

  @impl true
  def version, do: Provenance.host_cli_version()

  @impl true
  def version_floor, do: Provenance.minimum_version()

  @impl true
  def meets_version_floor?, do: Provenance.host_cli_version_meets_floor?()

  @impl true
  def reported_version(init), do: Provenance.child_reported_version(init)

  @impl true
  def executable_evidence, do: Provenance.executable_evidence()

  @impl true
  def grant_ceilings(scope), do: Grants.ceilings(scope)

  @impl true
  def grants_held, do: Grants.held()

  @impl true
  defdelegate grant(scope), to: Grants

  @impl true
  defdelegate allow(token, names, profiles), to: Grants

  @impl true
  defdelegate allows?(grant, tool), to: Grants

  @impl true
  defdelegate revoke(token), to: Grants

  @impl true
  defdelegate revoke_run(run_id), to: Grants

  @impl true
  defdelegate lookup(token), to: Grants

  @impl true
  defdelegate spend(token, tool), to: Grants

  @impl true
  def decode(line), do: Events.parse_event(line)

  @impl true
  def event(%Event{} = event), do: event
  def event(raw) when is_map(raw), do: %Event{kind: kind(raw), subtype: subtype(raw), raw: raw}

  @impl true
  def fold(lines), do: Fold.events(lines)

  @impl true
  def result_line?(raw), do: Events.result_event?(raw)

  @impl true
  def classify_result(raw), do: Events.classify_result(raw)

  @impl true
  def lifecycle(raw), do: Events.harness_events(raw)

  @impl true
  def block_deltas(raw), do: Events.block_deltas(raw)

  @impl true
  def blocks, do: Events.blocks()

  @impl true
  def tool_label(line), do: Events.tool_label(line)

  @impl true
  def tool_events(raw), do: Events.tool_events(raw)

  @impl true
  def spawning_tools, do: Events.spawning_tools()

  @impl true
  def sub_agent_turns(raw), do: Events.sub_agent_turns(raw)

  defp subtype(raw) do
    case Map.get(raw, "subtype") do
      subtype when is_binary(subtype) -> subtype
      _absent -> nil
    end
  end

  defp kind(raw) do
    if Events.init_event?(raw), do: :init, else: named_kind(raw)
  end

  defp named_kind(%{"type" => "system"}), do: :system
  defp named_kind(%{"type" => "result"}), do: :result
  defp named_kind(%{"type" => "stream_event"}), do: :stream
  defp named_kind(%{"type" => "assistant"}), do: :assistant
  defp named_kind(%{"type" => "user"}), do: :user
  defp named_kind(_event), do: :other
end
