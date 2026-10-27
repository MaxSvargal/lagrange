defmodule Lagrange.Platform.Drain.Signal do
  @moduledoc """
  Takes `SIGTERM` from `:erl_signal_handler` so the node drains before it
  stops (`deployment/FR-070`). Every other signal keeps the default handling.
  """

  @behaviour :gen_event

  @server :erl_signal_server
  @default :erl_signal_handler

  @spec install() :: :ok
  def install do
    if __MODULE__ in :gen_event.which_handlers(@server) do
      :ok
    else
      :ok = :gen_event.swap_handler(@server, {@default, :swap}, {__MODULE__, []})
    end
  end

  @impl true
  def init(_), do: {:ok, nil}

  @impl true
  def handle_event(:sigterm, state) do
    spawn(fn ->
      Lagrange.Platform.Drain.begin()
      :init.stop()
    end)

    {:ok, state}
  end

  def handle_event(signal, state) do
    _ = @default.handle_event(signal, state)
    {:ok, state}
  end

  @impl true
  def handle_call(_request, state), do: {:ok, :ok, state}
end
