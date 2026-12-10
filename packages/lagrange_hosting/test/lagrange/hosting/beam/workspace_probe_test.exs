defmodule Lagrange.Hosting.Beam.WorkspaceProbeTest do
  @moduledoc "The remote gateway's workspace probe (`sandbox/FR-345`) against a client that answers as the gateway's does."
  # Sync: node_global -- the fake client holds the default gateway client's registered name.
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.Beam.WorkspaceProbe

  defmodule FakeClient do
    use GenServer

    def start_link({name, root}), do: GenServer.start_link(__MODULE__, root, name: name)

    @impl true
    def init(root), do: {:ok, root}

    @impl true
    def handle_call({:request, :workspace, {:hand_off, _sandbox}, _wait}, _from, root) do
      send(:probe_test, :handed_off_here)
      {:reply, :ok, root}
    end

    def handle_call({:request, :start, {:provision, sandbox}, _wait}, _from, root),
      do: {:reply, {:ok, sandbox}, root}

    def handle_call({:request, :call, {:call, _sandbox, opaque, _timeout}, _wait}, _from, root) do
      {:opaque, binary} = opaque
      {module, function, args} = :erlang.binary_to_term(binary)
      workspace = Path.join([root, ".gateway-probe", "workspaces", "gw"])
      args = Enum.map(args, &String.replace_prefix(&1, "/workspace", workspace))
      {:reply, {:opaque, :erlang.term_to_binary({:ok, apply(module, function, args)})}, root}
    end

    def handle_call({:request, _verb, _args, _wait}, _from, root), do: {:reply, :ok, root}
  end

  defmodule Transport do
    def socket("gw"), do: {:ok, :persistent_term.get(:probe_socket)}
  end

  setup do
    Process.register(self(), :probe_test)
    root = Lagrange.Storage.Filesystem.root()
    start_supervised!({FakeClient, {ExSandbox.Mechanism.Gateway, root}}, id: :local)
    start_supervised!({FakeClient, {:probe_client, root}}, id: :remote)
    :ok
  end

  test "a gateway that copies the file and reads the env file passes" do
    assert WorkspaceProbe.run(:probe_client, "gw") == :ok
    assert_received :handed_off_here
  end

  test "a gateway with a workspace service gets the probe's files on its own disk and hands them off there" do
    socket = "/tmp/lg-probe-#{System.unique_integer([:positive])}.sock"
    :persistent_term.put(:probe_socket, socket)
    on_exit(fn -> :persistent_term.erase(:probe_socket) end)

    start_supervised!(
      {Lagrange.Storage.Backend.Service,
       socket: socket, tenants_root: Lagrange.Storage.Filesystem.root()}
    )

    assert WorkspaceProbe.run(:probe_client, "gw", Transport) == :ok
    refute_received :handed_off_here
  end
end
