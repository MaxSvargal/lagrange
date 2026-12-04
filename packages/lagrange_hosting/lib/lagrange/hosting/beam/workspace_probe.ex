defmodule Lagrange.Hosting.Beam.WorkspaceProbe do
  @moduledoc """
  The workspace check a remote gateway passes before it takes placements
  (`sandbox/FR-345`): a probe sandbox on that gateway, its workspace handed
  off on this host, copies a file with `File.cp/2` and reads a 0600 env file.
  The probe's workspace is removed either way.
  """
  @moduledoc tier: :internal

  alias ExSandbox.Mechanism.Gateway, as: Client

  @timeout 60_000

  @doc "Runs the probe through the client `client` of the gateway `gateway_id`."
  @spec run(GenServer.name(), String.t()) :: :ok | {:error, term()}
  def run(client, gateway_id) do
    case Lagrange.Storage.Filesystem.root() do
      root when is_binary(root) -> probe(client, Path.join([root, ".gateway-probe", gateway_id]))
      nil -> {:error, :no_workspace_root}
    end
  end

  defp probe(client, workspace) do
    sandbox = %ExSandbox.Sandbox{
      id: "gateway-probe-#{System.os_time(:millisecond)}",
      owner_ref: "gateway-probe",
      template_ref: "gateway-probe",
      cpu_limit: 500,
      memory_limit_mb: 256,
      disk_quota_mb: 64,
      workspace_path: workspace,
      listed: false,
      context: %{network_allowlist: []}
    }

    File.rm_rf!(workspace)
    File.mkdir_p!(workspace)
    File.write!(Path.join(workspace, "source.txt"), "probe\n")
    env = Path.join(workspace, ".lagrange-probe.env")
    File.write!(env, "PROBE=1\n")
    File.chmod!(env, 0o600)

    try do
      with :ok <- step(:hand_off, Client.request_on(Client, :workspace, {:hand_off, sandbox})),
           {:ok, provisioned} <- step(:provision, request(client, :start, {:provision, sandbox})) do
        try do
          inside(client, provisioned)
        after
          request(client, :stop, {:destroy, provisioned})
        end
      end
    after
      File.rm_rf(workspace)
    end
  end

  defp inside(client, sandbox) do
    copied = call(client, sandbox, File, :cp, ["/workspace/source.txt", "/workspace/copy.txt"])
    read = call(client, sandbox, File, :read, ["/workspace/.lagrange-probe.env"])

    case {copied, read} do
      {{:ok, :ok}, {:ok, {:ok, "PROBE=1\n"}}} -> :ok
      {{:ok, :ok}, read} -> {:error, {:env, read}}
      {copied, _read} -> {:error, {:copy, copied}}
    end
  end

  defp call(client, sandbox, module, function, args) do
    client
    |> request(
      :call,
      {:call, sandbox, {:opaque, :erlang.term_to_binary({module, function, args})}, @timeout}
    )
    |> unwrap()
  end

  defp unwrap({:opaque, binary}) when is_binary(binary),
    do: Plug.Crypto.non_executable_binary_to_term(binary)

  defp unwrap(other), do: other

  defp request(client, verb, args), do: Client.request_on(client, verb, args, @timeout)

  defp step(_name, :ok), do: :ok
  defp step(_name, {:ok, _value} = ok), do: ok
  defp step(name, other), do: {:error, {name, other}}
end
