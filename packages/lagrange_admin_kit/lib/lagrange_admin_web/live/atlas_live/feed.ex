defmodule LagrangeAdminWeb.AtlasLive.Feed do
  @moduledoc """
  The node's live work, read at most once per TTL however many `/agents/live`
  sockets are open (`admin-console/FR-027`). The first socket to find the
  snapshot stale reads it and publishes it; every socket subscribed to
  `topic/0` receives `{LagrangeAdminWeb.AtlasLive.Feed, snapshot}`. A reader
  that dies frees the read for the next socket.

  A TTL of 0 shares nothing: every socket reads its own snapshot.
  """
  @moduledoc tier: :public
  use GenServer

  @topic "admin:atlas_live"

  @type checkout :: {:fresh, map()} | {:read, map() | nil} | {:wait, map() | nil}

  def start_link(opts),
    do: GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))

  @spec topic() :: String.t()
  def topic, do: @topic

  @doc """
  `{:fresh, snapshot}` while the last snapshot is within the TTL;
  `{:read, last}` when the caller is to read it and `publish/2` it;
  `{:wait, last}` while another socket reads it.
  """
  @spec checkout(GenServer.server()) :: checkout()
  def checkout(server \\ __MODULE__), do: GenServer.call(server, :checkout)

  @doc "Keeps `snapshot` for the TTL and broadcasts it."
  @spec publish(map(), GenServer.server()) :: :ok
  def publish(snapshot, server \\ __MODULE__), do: GenServer.call(server, {:publish, snapshot})

  @doc "Gives up the caller's read, so the next socket takes it."
  @spec release(GenServer.server()) :: :ok
  def release(server \\ __MODULE__), do: GenServer.call(server, :release)

  @impl true
  def init(opts) do
    ttl =
      Keyword.get_lazy(opts, :ttl_ms, fn ->
        :lagrange_admin_kit
        |> Lagrange.Config.get_env(__MODULE__, [])
        |> Keyword.get(:ttl_ms, 4_000)
      end)

    {:ok,
     %{
       ttl: ttl,
       topic: Keyword.get(opts, :topic, @topic),
       snapshot: nil,
       read_at: nil,
       reader: nil
     }}
  end

  @impl true
  def handle_call(:checkout, _from, %{ttl: 0} = state), do: {:reply, {:read, nil}, state}

  def handle_call(:checkout, {pid, _tag}, state) do
    cond do
      fresh?(state) ->
        {:reply, {:fresh, state.snapshot}, state}

      state.reader ->
        {:reply, {:wait, state.snapshot}, state}

      true ->
        {:reply, {:read, state.snapshot}, %{state | reader: {pid, Process.monitor(pid)}}}
    end
  end

  def handle_call({:publish, _snapshot}, _from, %{ttl: 0} = state), do: {:reply, :ok, state}

  def handle_call({:publish, snapshot}, {pid, _tag}, state) do
    Phoenix.PubSub.broadcast(
      Lagrange.Platform.Config.pubsub(),
      state.topic,
      {__MODULE__, snapshot}
    )

    {:reply, :ok,
     %{release(state, pid) | snapshot: snapshot, read_at: System.monotonic_time(:millisecond)}}
  end

  def handle_call(:release, {pid, _tag}, state), do: {:reply, :ok, release(state, pid)}

  @impl true
  def handle_info({:DOWN, ref, :process, _pid, _reason}, %{reader: {_reader, ref}} = state),
    do: {:noreply, %{state | reader: nil}}

  def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:noreply, state}

  defp release(%{reader: {pid, ref}} = state, pid) do
    Process.demonitor(ref, [:flush])
    %{state | reader: nil}
  end

  defp release(state, _pid), do: state

  defp fresh?(%{read_at: nil}), do: false

  defp fresh?(state), do: System.monotonic_time(:millisecond) - state.read_at < state.ttl
end
