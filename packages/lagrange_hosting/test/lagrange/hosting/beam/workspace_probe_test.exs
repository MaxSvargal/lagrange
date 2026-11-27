defmodule Lagrange.Hosting.Beam.WorkspaceProbeTest do
  @moduledoc "The remote gateway's workspace probe (`sandbox/FR-345`) against a client that answers as the gateway's does."
  use ExUnit.Case, async: false

  alias ExSandbox.Gateway.Protocol
  alias Lagrange.Hosting.Beam.WorkspaceProbe

  defmodule FakeClient do
    use GenServer

    def start_link({name, root}), do: GenServer.start_link(__MODULE__, root, name: name)

    @impl true
    def init(root), do: {:ok, root}

    @impl true
    def handle_call({:request, :start, {:provision, sandbox}, _wait}, _from, root),
      do: {:reply, {:ok, sandbox}, root}

    def handle_call({:request, :call, {:call, _sandbox, opaque, _timeout}, _wait}, _from, root) do
      {module, function, args} = Protocol.unwrap(opaque)
      workspace = Path.join([root, ".gateway-probe", "gw"])
      args = Enum.map(args, &String.replace_prefix(&1, "/workspace", workspace))
      {:reply, {:ok, apply(module, function, args)}, root}
    end

    def handle_call({:request, _verb, _args, _wait}, _from, root), do: {:reply, :ok, root}
  end

  setup do
    root = Path.join(System.tmp_dir!(), "workspace-probe-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    previous = Application.get_env(:lagrange_storage, Lagrange.Storage.Filesystem)
    Application.put_env(:lagrange_storage, Lagrange.Storage.Filesystem, root: root)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:lagrange_storage, Lagrange.Storage.Filesystem, previous),
        else: Application.delete_env(:lagrange_storage, Lagrange.Storage.Filesystem)

      File.rm_rf(root)
    end)

    start_supervised!({FakeClient, {ExSandbox.Mechanism.Gateway, root}}, id: :local)
    start_supervised!({FakeClient, {:probe_client, root}}, id: :remote)
    :ok
  end

  test "a gateway that copies the file and reads the env file passes" do
    assert WorkspaceProbe.run(:probe_client, "gw") == :ok
  end
end
