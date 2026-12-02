defmodule Lagrange.Storage.Backend.Gateway do
  @moduledoc """
  A workspace homed on a remote gateway (`sandbox/FR-1559`): each request is
  one framed round trip to that gateway's `Lagrange.Storage.Backend.Service`
  over the unix socket of its link, which `transport.socket(ref)` names. No
  shared filesystem is involved.
  """
  @behaviour Lagrange.Storage.Backend

  @timeout_ms 120_000

  @impl true
  def call({transport, ref}, request), do: round_trip(transport, ref, request, nil)

  @impl true
  def stream({transport, ref}, {:run, root, argv, opts}, on_output),
    do: round_trip(transport, ref, {:run, root, argv, Keyword.put(opts, :stream, true)}, on_output)

  defp round_trip(transport, ref, request, on_output) do
    with {:ok, path} <- transport.socket(ref),
         {:ok, socket} <-
           :gen_tcp.connect({:local, path}, 0, [:binary, packet: 4, active: false], 5_000) do
      tag = make_ref()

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
