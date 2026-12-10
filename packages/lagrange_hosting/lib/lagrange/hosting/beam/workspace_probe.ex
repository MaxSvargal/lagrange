defmodule Lagrange.Hosting.Beam.WorkspaceProbe do
  @moduledoc """
  The workspace check a remote gateway passes before it takes placements
  (`sandbox/FR-345`): a probe sandbox on that gateway copies a file with
  `File.cp/2` and reads a 0600 env file. A gateway with a workspace service
  gets the probe's workspace on its own disk through that service and hands it
  off there (`sandbox/FR-1559`); one without reaches it on this host's disk,
  handed off here. The probe's workspace is removed either way.
  """
  @moduledoc tier: :internal

  alias ExSandbox.Mechanism.Gateway, as: Client
  alias Lagrange.Hosting.Beam.WorkspaceHomes
  alias Lagrange.Storage.Backend.Gateway, as: Remote
  alias Lagrange.Storage.Backend.Local

  @timeout 60_000

  @doc """
  Runs the probe through the client `client` of the gateway `gateway_id`,
  whose workspace service `transport` reaches.
  """
  @spec run(GenServer.name(), String.t(), module()) :: :ok | {:error, term()}
  def run(client, gateway_id, transport \\ WorkspaceHomes) do
    case Lagrange.Storage.Filesystem.root() do
      root when is_binary(root) ->
        workspace = Path.join([root, ".gateway-probe", "workspaces", gateway_id])
        probe(client, disk(transport, gateway_id), workspace)

      nil ->
        {:error, :no_workspace_root}
    end
  end

  defp disk(transport, gateway_id) do
    if WorkspaceHomes.served?(transport, gateway_id),
      do: {Remote, {transport, gateway_id}},
      else: {Local, nil}
  end

  defp probe(client, {backend, at} = disk, workspace) do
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

    try do
      with :ok <- step(:workspace, prepare(disk, workspace)),
           :ok <- step(:hand_off, hand_off(backend, sandbox)),
           {:ok, provisioned} <- step(:provision, request(client, :start, {:provision, sandbox})) do
        try do
          inside(client, provisioned)
        after
          request(client, :stop, {:destroy, provisioned})
        end
      end
    after
      backend.call(at, {:rm_rf, workspace, ""})
    end
  end

  defp prepare({backend, at}, workspace) do
    with {:ok, _removed} <- backend.call(at, {:rm_rf, workspace, ""}),
         :ok <- backend.call(at, {:mkdir_p, workspace, ""}),
         :ok <- backend.call(at, {:write, workspace, "source.txt", "probe\n", nil}) do
      backend.call(at, {:write, workspace, ".lagrange-probe.env", "PROBE=1\n", 0o600})
    end
  end

  defp hand_off(Local, sandbox), do: Client.request_on(Client, :workspace, {:hand_off, sandbox})
  defp hand_off(Remote, _sandbox), do: :ok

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
