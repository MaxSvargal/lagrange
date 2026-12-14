defmodule Lagrange.Storage.Backend.Gateway do
  @moduledoc """
  A workspace homed on a remote gateway (`sandbox/FR-1559`): each request is
  one framed round trip to that gateway's `Lagrange.Storage.Backend.Service`
  over the unix socket of its link, which `transport.socket(ref)` names. No
  shared filesystem is involved.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Storage.Backend

  @timeout_ms 120_000

  @impl true
  def call({transport, ref}, request), do: round_trip(transport, ref, request, nil)

  @impl true
  def stream({transport, ref}, {:run, root, argv, opts}, on_output),
    do:
      round_trip(transport, ref, {:run, root, argv, Keyword.put(opts, :stream, true)}, on_output)

  @impl true
  def start({transport, ref}, {:run, root, argv, opts}, owner) do
    request = {:run, root, argv, opts |> Keyword.put(:stream, true) |> Keyword.put(:stdin, true)}

    with {:ok, path} <- transport.socket(ref),
         {:ok, socket} <-
           :gen_tcp.connect({:local, path}, 0, [:binary, packet: 4, active: false], 5_000) do
      tag = System.unique_integer([:positive])

      case :gen_tcp.send(socket, :erlang.term_to_binary({tag, request})) do
        :ok ->
          relay = spawn(fn -> receive(do: (:go -> run_relay(socket, tag, owner))) end)
          :ok = :gen_tcp.controlling_process(socket, relay)
          send(relay, :go)
          {:ok, relay}

        {:error, reason} ->
          :gen_tcp.close(socket)
          unreachable({:error, reason})
      end
    else
      {:error, reason} -> unreachable({:error, reason})
    end
  end

  # Relays the home's output frames to `owner` as a port's messages, and the
  # owner's input, EOF and termination to the home as frames.
  defp run_relay(socket, tag, owner) do
    ref = Process.monitor(owner)
    :ok = :inet.setopts(socket, active: :once)
    running(socket, tag, owner, ref)
  end

  defp running(socket, tag, owner, ref) do
    receive do
      {:tcp, ^socket, frame} ->
        case :erlang.binary_to_term(frame, [:safe]) do
          {^tag, {:output, chunk}} ->
            send(owner, {self(), {:data, chunk}})
            :ok = :inet.setopts(socket, active: :once)
            running(socket, tag, owner, ref)

          {^tag, {:ok, %{status: status}}} ->
            send(owner, {self(), {:exit_status, status}})
            :gen_tcp.close(socket)

          {^tag, {:error, _reason}} ->
            send(owner, {self(), {:exit_status, 255}})
            :gen_tcp.close(socket)
        end

      {:tcp_closed, ^socket} ->
        send(owner, {self(), {:exit_status, 255}})

      {:write, data} ->
        :gen_tcp.send(socket, :erlang.term_to_binary({tag, {:stdin, IO.iodata_to_binary(data)}}))
        running(socket, tag, owner, ref)

      :close ->
        :gen_tcp.send(socket, :erlang.term_to_binary({tag, :stdin_close}))
        running(socket, tag, owner, ref)

      :terminate ->
        :gen_tcp.send(socket, :erlang.term_to_binary({tag, :cancel}))
        running(socket, tag, owner, ref)

      {:DOWN, ^ref, :process, _owner, _reason} ->
        :gen_tcp.close(socket)
    end
  end

  @impl true
  def watch({transport, ref}, root, subscriber) do
    with {:ok, path} <- transport.socket(ref),
         {:ok, socket} <-
           :gen_tcp.connect({:local, path}, 0, [:binary, packet: 4, active: false], 5_000) do
      tag = System.unique_integer([:positive])

      with :ok <- :gen_tcp.send(socket, :erlang.term_to_binary({tag, {:watch, root, :on}})),
           {:answer, :ok} <- receive_answer(socket, tag, nil, @timeout_ms) do
        pid = spawn_link(fn -> relay(socket, tag, root, subscriber) end)
        :ok = :gen_tcp.controlling_process(socket, pid)
        send(pid, :go)
        {:ok, pid}
      else
        refused ->
          :gen_tcp.close(socket)
          unreachable(refused)
      end
    else
      {:error, reason} -> unreachable({:error, reason})
    end
  end

  # Relays the home's change frames as `FileSystem` events, and sends
  # `watch(off)` when told to stop; a dropped link ends the watch with `:stop`.
  defp relay(socket, tag, root, subscriber) do
    Process.flag(:trap_exit, true)
    receive(do: (:go -> :ok))
    :ok = :inet.setopts(socket, active: :once)
    relaying(socket, tag, root, subscriber)
  end

  defp relaying(socket, tag, root, subscriber) do
    receive do
      {:tcp, ^socket, frame} ->
        {^tag, {:changed, rels}} = :erlang.binary_to_term(frame, [:safe])

        for rel <- rels,
            do: send(subscriber, Lagrange.Storage.Backend.Local.file_event(root, rel))

        :ok = :inet.setopts(socket, active: :once)
        relaying(socket, tag, root, subscriber)

      {:tcp_closed, ^socket} ->
        send(subscriber, {:file_event, self(), :stop})

      :unwatch ->
        off(socket, tag, root)

      {:EXIT, _from, _reason} ->
        off(socket, tag, root)
    end
  end

  defp off(socket, tag, root) do
    _ = :gen_tcp.send(socket, :erlang.term_to_binary({tag, {:watch, root, :off}}))
    :gen_tcp.close(socket)
  end

  defp round_trip(transport, ref, request, on_output) do
    with {:ok, path} <- transport.socket(ref),
         {:ok, socket} <-
           :gen_tcp.connect({:local, path}, 0, [:binary, packet: 4, active: false], 5_000) do
      tag = System.unique_integer([:positive])

      try do
        with :ok <- :gen_tcp.send(socket, :erlang.term_to_binary({tag, request})) do
          receive_answer(socket, tag, on_output, timeout(request))
        end
      after
        :gen_tcp.close(socket)
      end
    end
    |> unreachable()
  end

  defp receive_answer(socket, tag, on_output, timeout) do
    case :gen_tcp.recv(socket, 0, timeout) do
      {:ok, frame} ->
        case :erlang.binary_to_term(frame, [:safe]) do
          {^tag, {:output, chunk}} ->
            if on_output, do: on_output.(chunk)
            receive_answer(socket, tag, on_output, timeout)

          {^tag, answer} ->
            {:answer, answer}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp timeout({:run, _root, _argv, opts}) do
    case Keyword.get(opts, :timeout, :infinity) do
      :infinity -> :infinity
      ms -> ms + @timeout_ms
    end
  end

  defp timeout(_request), do: @timeout_ms

  defp unreachable({:answer, answer}), do: answer
  defp unreachable({:error, reason}), do: {:error, {:workspace_unreachable, reason}}
end
