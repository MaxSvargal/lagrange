defmodule Lagrange.Hosting.SandboxProbe do
  @moduledoc """
  The sandbox launch probe a host runs from a release slot before it serves
  (`deployment/FR-218`): one sandbox provisioned through the mechanism the
  `beam` stack would launch with, a value read from inside it, then destroyed
  with its storage removed. `builder_platform`'s probe unit evaluates `run/0`.
  """

  alias Lagrange.Hosting.Registry

  @doc """
  The mechanism the probe launches through: what `beam` resolves to, so the
  probe and a provision agree on the gateway (`deployment/FR-218/S4`).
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
      disk_quota_mb: 64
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
  non-zero on a failure (`deployment/FR-218/S2`, `S3`).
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

  defp storage(sandbox) do
    case Lagrange.Config.get_env(:ex_sandbox, :beam, [])[:storage_root] do
      root when is_binary(root) -> Path.join(root, sandbox.id)
      nil -> nil
    end
  end
end
