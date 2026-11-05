defmodule Lagrange.Hosting.SandboxProbe do
  @moduledoc """
  The sandbox launch probe a host runs from a release slot before it serves
  (`deployment/FR-232`): one sandbox provisioned through the mechanism the
  `beam` stack would launch with, a value read from inside it, then destroyed
  with its storage removed. `builder_platform`'s probe unit evaluates `run/0`.
  """

  alias Lagrange.Hosting.Registry

  @doc """
  The mechanism the probe launches through: what `beam` resolves to, so the
  probe and a provision agree on the gateway (`deployment/FR-232/S4`).
  """
  @spec mechanism() :: module()
  def mechanism, do: Registry.resolve(:beam)

  @doc """
  Provisions one small sandbox through `mechanism`, reads its code root and
  destroys it; the sandbox's storage is removed either way. `:id` names the
  sandbox, `release-probe-<ms>` by default.
  """
  @spec probe(module(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def probe(mechanism, opts \\ []) do
    sandbox = %ExSandbox.Sandbox{
      id: Keyword.get_lazy(opts, :id, fn -> "release-probe-#{System.os_time(:millisecond)}" end),
      owner_ref: "release-probe",
      template_ref: "release-probe",
      cpu_limit: 500,
      memory_limit_mb: 256,
      disk_quota_mb: 64,
      listed: false
    }

    answer =
      case mechanism.provision(sandbox) do
        {:ok, provisioned} ->
          answer = mechanism.call(provisioned, :code, :root_dir, [])
          mechanism.destroy(provisioned)
          answer

        failed ->
          failed
      end

    if storage = storage(sandbox), do: File.rm_rf(storage)
    answer
  end

  @doc """
  `probe/2` from a release `eval`: loads the configuration, dials the gateway
  when `mechanism/0` is its client, prints `report/1`'s line and halts
  non-zero on a failure (`deployment/FR-232/S2`, `S3`).
  """
  @spec run() :: :ok
  def run do
    Application.load(:ex_sandbox)
    Application.load(:lagrange_hosting)
    mechanism = mechanism()

    if mechanism == ExSandbox.Mechanism.Gateway do
      {:ok, _client} =
        ExSandbox.Mechanism.Gateway.start_link(socket_path: Registry.gateway_socket())
    end

    case report(probe(mechanism)) do
      :ok -> :ok
      :error -> System.halt(1)
    end
  end

  @doc """
  Prints the probe's line: `probe_sandbox: ok -- ...` on standard output, or
  `probe_sandbox: FAILED -- <reason>` on standard error, answering `:error`.
  """
  @spec report({:ok, String.t()} | {:error, term()}) :: :ok | :error
  def report({:ok, root}),
    do: IO.puts("probe_sandbox: ok -- a sandbox booted from #{root} and was stopped")

  def report({:error, reason}) do
    IO.puts(:stderr, "probe_sandbox: FAILED -- #{inspect(reason)}; the log above says why")
    :error
  end

  @typedoc "One row of `capabilities/0`."
  @type capability :: %{
          name: atom(),
          available: boolean(),
          gating: boolean(),
          detail: String.t()
        }

  @typedoc "The host's capability table: the gating rows that are not available are `blocking`."
  @type capability_report :: %{
          tier: String.t(),
          capabilities: [capability()],
          blocking: [atom()]
        }

  @doc false
  @spec capabilities() :: capability_report()
  def capabilities do
    gating = ExSandbox.Capability.gating_defaults()

    rows =
      for report <- ExSandbox.Capability.check_all(),
          do: %{
            name: report.name,
            available: report.available?,
            gating: report.name in gating,
            detail: report.detail
          }

    blocking = for row <- rows, row.gating and not row.available, do: row.name
    %{tier: ExSandbox.Hardening.tier(), capabilities: rows, blocking: blocking}
  end

  @doc false
  @spec report_capabilities(capability_report()) :: :ok | :error
  def report_capabilities(%{tier: tier, capabilities: rows, blocking: blocking}) do
    IO.puts("tier: #{tier}\n")

    for row <- rows do
      mark = if row.available, do: "ok ", else: "NO "
      gate = if row.gating, do: "gating", else: "      "
      IO.puts("  #{mark} #{gate}  #{row.name}")
      IO.puts("                 #{row.detail}")
    end

    IO.puts("")

    if blocking == [] do
      IO.puts("this host can confine: every gating capability is available")
    else
      IO.puts("this host CANNOT confine; missing, and gating: #{Enum.join(blocking, ", ")}")
      :error
    end
  end

  @doc """
  What the library finds on this host (`deployment/FR-233/S2`), from a release
  `eval`: the hardening tier, one row per capability marked `ok` or `NO` and
  `gating` when a mechanism is gated on it by default, then the verdict. Halts
  1 when a gating capability is missing.
  """
  @spec run_capabilities() :: :ok
  def run_capabilities do
    case report_capabilities(capabilities()) do
      :ok -> :ok
      :error -> System.halt(1)
    end
  end

  defp storage(sandbox) do
    case Lagrange.Config.get_env(:ex_sandbox, :beam, [])[:storage_root] do
      root when is_binary(root) -> Path.join(root, sandbox.id)
      nil -> nil
    end
  end
end
