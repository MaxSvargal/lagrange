defmodule Lagrange.Hosting.Beam.Link do
  @moduledoc """
  A unix socket on this host that carries each connection to a remote
  gateway's socket over `ssh <target> connect` (`sandbox/FR-337`), so a
  `ExSandbox.Mechanism.Gateway` client reaches that gateway as it reaches the
  local one. The socket's directory is readable by this account only.
  """
  @moduledoc tier: :internal

  use GenServer

  require Logger

  alias Lagrange.Hosting.Beam.Remote

  @spec start_link({String.t(), String.t(), GenServer.name()}) :: GenServer.on_start()
  def start_link({target, path, name}),
    do: GenServer.start_link(__MODULE__, {target, path}, name: name)

  @doc "The socket path of the link to gateway `gateway_id`."
  @spec path(String.t()) :: String.t()
  def path(gateway_id) do
    dir = Path.join(System.tmp_dir!(), "lagrange-gateway-link")
    File.mkdir_p!(dir)
    File.chmod!(dir, 0o700)
    Path.join(dir, "#{:erlang.phash2(gateway_id)}.sock")
  end

  @impl GenServer
  def init({target, path}) do
    _ = File.rm(path)

    case :gen_tcp.listen(0, [:binary, ifaddr: {:local, path}, active: false]) do
      {:ok, listen} ->
        parent = self()
        spawn_link(fn -> accept(listen, target, parent) end)
        {:ok, %{listen: listen, path: path}}

      {:error, reason} ->
        {:stop, {:listen, path, reason}}
    end
  end

  @impl GenServer
  def terminate(_reason, state) do
    :gen_tcp.close(state.listen)
    File.rm(state.path)
  end

  defp accept(listen, target, parent) do
    {:ok, socket} = :gen_tcp.accept(listen)
    bridge = spawn_link(fn -> receive(do: (:go -> bridge(socket, target))) end)
    :ok = :gen_tcp.controlling_process(socket, bridge)
    send(bridge, :go)
    accept(listen, target, parent)
  end

  defp bridge(socket, target) do
    [ssh | args] = Remote.command(target, "connect")

    port =
      Port.open({:spawn_executable, System.find_executable(ssh)}, [
        :binary,
        :exit_status,
        args: args
      ])

    :ok = :inet.setopts(socket, active: true)
    pump(socket, port, target)
  end

  defp pump(socket, port, target) do
    receive do
      {:tcp, ^socket, data} ->
        Port.command(port, data)
        pump(socket, port, target)

      {^port, {:data, data}} ->
        :gen_tcp.send(socket, data)
        pump(socket, port, target)

      {:tcp_closed, ^socket} ->
        close(port)

      {:tcp_error, ^socket, _reason} ->
        close(port)

      {^port, {:exit_status, status}} ->
        Logger.debug("hosting: the link to #{target} closed (ssh exit #{status})")
        :gen_tcp.close(socket)
    end
  end

  defp close(port) do
    Port.close(port)
  rescue
    ArgumentError -> :ok
  end
end
