defmodule Lagrange.Hosting.Beam.Link do
  @moduledoc """
  A unix socket on this host that carries each connection to a remote
  gateway's socket over `ssh <target> connect` (`sandbox/FR-337`), so a
  `ExSandbox.Mechanism.Gateway` client reaches that gateway as it reaches the
  local one, or over `ssh <target> connect workspace` to its workspace
  service (`sandbox/FR-1559`). The socket's directory is readable by this account only.
  """
  @moduledoc tier: :internal

  use GenServer

  require Logger

  alias Lagrange.Hosting.Beam.Remote

  @spec start_link(
          {String.t(), String.t(), GenServer.name()}
          | {String.t(), String.t(), GenServer.name(), [String.t()]}
        ) :: GenServer.on_start()
  def start_link({target, path, name}), do: start_link({target, path, name, ["connect"]})

  def start_link({target, path, name, argv}),
    do: GenServer.start_link(__MODULE__, {target, path, argv}, name: name)

  @doc "The socket path of the link to gateway `gateway_id`'s socket or workspace service."
  @spec path(String.t(), :gateway | :workspace) :: String.t()
  def path(gateway_id, kind \\ :gateway) do
    dir = Path.join(System.tmp_dir!(), "lagrange-gateway-link")
    File.mkdir_p!(dir)
    File.chmod!(dir, 0o700)

    name =
      if kind == :gateway,
        do: :erlang.phash2(gateway_id),
        else: "#{:erlang.phash2(gateway_id)}-#{kind}"

    Path.join(dir, "#{name}.sock")
  end

  @impl GenServer
  def init({target, path, argv}) do
    _ = File.rm(path)

    case :gen_tcp.listen(0, [:binary, ifaddr: {:local, path}, active: false]) do
      {:ok, listen} ->
        parent = self()
        spawn_link(fn -> accept(listen, {target, argv}, parent) end)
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

  defp bridge(socket, {target, [verb | rest]}) do
    [ssh | args] = Remote.command(target, verb) ++ rest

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
