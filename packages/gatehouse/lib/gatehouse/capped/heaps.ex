defmodule Gatehouse.Capped.Heaps do
  @moduledoc """
  The largest heap a step's processes held right after a garbage collection
  (`verification/FR-905`). One process holds the node's system monitor with a
  `large_heap` floor and keeps, per watched group leader, the largest heap a
  process sharing that leader reported. A collection runs when a heap fills,
  which follows the step's allocations and not the clock, so a slow host does
  not move the figure the way a timed sample of the node does.
  """
  @moduledoc tier: :internal

  use GenServer

  @floor_bytes 4 * 1024 * 1024

  @doc "The figure a watched step reads when no process of it passed the floor."
  def floor_bytes, do: @floor_bytes

  @doc """
  `:ok` once this process holds the node's system monitor, `:taken` when
  another process holds it; that holder is never displaced.
  """
  def ensure do
    pid =
      case GenServer.start(__MODULE__, nil, name: __MODULE__) do
        {:ok, pid} -> pid
        {:error, {:already_started, pid}} -> pid
      end

    case :erlang.system_monitor() do
      {^pid, _} ->
        :ok

      :undefined ->
        :erlang.system_monitor(pid, [{:large_heap, words(@floor_bytes)}])
        if match?({^pid, _}, :erlang.system_monitor()), do: :ok, else: :taken

      _other ->
        :taken
    end
  end

  @doc "Starts keeping the largest heap of the processes that share `leader`; `:late` when no answer comes within `timeout`."
  def watch(leader, timeout \\ 5000), do: call({:watch, leader}, timeout, :late)

  @doc "The largest heap in bytes reported for `leader`, at least the floor, the floor when no answer comes within `timeout`; forgets `leader`."
  def take(leader, timeout \\ 5000), do: call({:take, leader}, timeout, @floor_bytes)

  defp call(request, timeout, late) do
    GenServer.call(__MODULE__, request, timeout)
  catch
    :exit, {:timeout, _} -> late
  end

  @impl true
  def init(nil), do: {:ok, %{}}

  @impl true
  def handle_call({:watch, leader}, _from, peaks), do: {:reply, :ok, Map.put(peaks, leader, 0)}

  def handle_call({:take, leader}, _from, peaks) do
    {bytes, peaks} = Map.pop(peaks, leader, 0)
    {:reply, max(bytes, @floor_bytes), peaks}
  end

  @impl true
  def handle_info({:monitor, pid, :large_heap, info}, peaks) when map_size(peaks) > 0 do
    with {:group_leader, leader} <- Process.info(pid, :group_leader),
         %{^leader => peak} <- peaks do
      {:noreply, %{peaks | leader => max(peak, bytes(info))}}
    else
      _ -> {:noreply, peaks}
    end
  end

  def handle_info(_message, peaks), do: {:noreply, peaks}

  defp bytes(info) do
    words = Keyword.get(info, :heap_block_size, 0) + Keyword.get(info, :old_heap_block_size, 0)
    words * :erlang.system_info(:wordsize)
  end

  defp words(bytes), do: div(bytes, :erlang.system_info(:wordsize))
end
