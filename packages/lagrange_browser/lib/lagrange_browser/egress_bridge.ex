defmodule LagrangeBrowser.EgressBridge do
  @moduledoc """
  Carries a Docker capture sandbox's connections to its
  `LagrangeBrowser.EgressProxy`.

  Docker Desktop runs containers in a VM, and a host Unix socket bound into
  one refuses `connect` ("Not supported"). A `--network none` container then
  has one channel to the host: the stdin and stdout of a command run in it.
  This process runs `relay.mjs stdio <port>` there, which listens on the
  sandbox's loopback, and turns its frames into connections to the proxy's
  socket and back. The frame format is `relay.mjs`'s.

  A Beam (bwrap) sandbox shares the host kernel and binds the socket itself,
  so it needs no bridge.

  The bridge is started linked to the capture's worker and stopped by
  `LagrangeBrowser.BrowserSandbox.close/2`. When the relay exits the bridge
  stops `:normal`; the capture then sees its connections refused.
  """
  use GenServer

  require Logger

  @open 0
  @data 1
  @close 2
  @ready 3
  @ready_timeout 30_000

  @doc """
  Runs `command` (`{executable, args}`, the relay in stdio mode) and relays
  its connections to the Unix socket at `path`. Returns once the relay is
  listening.
  """
  @spec start_link({String.t(), [String.t()]}, String.t()) :: GenServer.on_start()
  def start_link(command, path) do
    with {:ok, pid} <- GenServer.start_link(__MODULE__, {command, path}) do
      case GenServer.call(pid, :await_ready, @ready_timeout + 1_000) do
        :ok ->
          {:ok, pid}

        {:error, reason} ->
          stop(pid)
          {:error, {:egress_relay, reason}}
      end
    end
  end

  @spec stop(pid()) :: :ok
  def stop(pid) do
    if Process.alive?(pid), do: GenServer.stop(pid, :normal)
    :ok
  catch
    :exit, _ -> :ok
  end

  @impl true
  def init({{executable, args}, path}) do
    port =
      Port.open({:spawn_executable, System.find_executable(executable) || executable}, [
        :binary,
        :exit_status,
        :use_stdio,
        args: args
      ])

    Process.send_after(self(), :ready_timeout, @ready_timeout)

    {:ok,
     %{port: port, path: path, pending: "", ready?: false, waiting: nil, conns: %{}, ids: %{}}}
  end

  @impl true
  def handle_call(:await_ready, _from, %{ready?: true} = state), do: {:reply, :ok, state}
  def handle_call(:await_ready, from, state), do: {:noreply, %{state | waiting: from}}

  @impl true
  def handle_info({port, {:data, bytes}}, %{port: port} = state) do
    {:noreply, frames(state.pending <> bytes, state)}
  end

  def handle_info({port, {:exit_status, status}}, %{port: port} = state) do
    if state.waiting, do: GenServer.reply(state.waiting, {:error, {:exit, status}})
    {:stop, :normal, %{state | port: nil, waiting: nil}}
  end

  def handle_info({:tcp, socket, bytes}, state) do
    with {:ok, id} <- Map.fetch(state.ids, socket), do: command(state, @data, id, bytes)
    {:noreply, state}
  end

  def handle_info({closed, socket}, state) when closed in [:tcp_closed, :tcp_error] do
    handle_info({closed, socket, nil}, state)
  end

  def handle_info({closed, socket, _reason}, state) when closed in [:tcp_closed, :tcp_error] do
    case Map.pop(state.ids, socket) do
      {nil, _ids} ->
        {:noreply, state}

      {id, ids} ->
        command(state, @close, id, "")
        {:noreply, %{state | ids: ids, conns: Map.delete(state.conns, id)}}
    end
  end

  def handle_info(:ready_timeout, %{ready?: false, waiting: waiting} = state)
      when waiting != nil do
    GenServer.reply(waiting, {:error, :timeout})
    {:noreply, %{state | waiting: nil}}
  end

  def handle_info(:ready_timeout, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, state) do
    Enum.each(state.conns, fn {_id, socket} -> :gen_tcp.close(socket) end)
    if state.port, do: Port.close(state.port)
    :ok
  catch
    :error, _ -> :ok
  end

  defp frames(<<op, id::32, length::32, payload::binary-size(length), rest::binary>>, state),
    do: frames(rest, frame(op, id, payload, state))

  defp frames(pending, state), do: %{state | pending: pending}

  defp frame(@ready, _id, _payload, state) do
    if state.waiting, do: GenServer.reply(state.waiting, :ok)
    %{state | ready?: true, waiting: nil}
  end

  defp frame(@open, id, _payload, state) do
    case :gen_tcp.connect({:local, state.path}, 0, [:binary, active: true], 5_000) do
      {:ok, socket} ->
        %{state | conns: Map.put(state.conns, id, socket), ids: Map.put(state.ids, socket, id)}

      {:error, reason} ->
        Logger.warning("capture egress bridge: proxy unreachable: #{inspect(reason)}")
        command(state, @close, id, "")
        state
    end
  end

  defp frame(@data, id, payload, state) do
    with {:ok, socket} <- Map.fetch(state.conns, id), do: :gen_tcp.send(socket, payload)
    state
  end

  defp frame(@close, id, _payload, state) do
    case Map.pop(state.conns, id) do
      {nil, _conns} ->
        state

      {socket, conns} ->
        :gen_tcp.close(socket)
        %{state | conns: conns, ids: Map.delete(state.ids, socket)}
    end
  end

  defp frame(_op, _id, _payload, state), do: state

  defp command(%{port: port}, op, id, payload) when is_port(port) do
    Port.command(port, <<op, id::32, byte_size(payload)::32, payload::binary>>)
  end

  defp command(_state, _op, _id, _payload), do: :ok
end
