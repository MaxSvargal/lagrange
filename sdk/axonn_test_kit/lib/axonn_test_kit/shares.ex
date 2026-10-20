defmodule AxonnTestKit.Shares do
  @moduledoc """
  The resources async test modules share, each held to its capacity
  (`testing/FR-027`). A claim names resources as `:name` (one unit),
  `name: n` or `name: :exclusive` (the whole capacity); it is granted whole,
  in arrival order, and held until its holder exits.

  `use AxonnTestKit.Shares` claims the module's `shares:` moduletag in
  `setup_all`; a case template calls `claim_tags/1` there to do the same.
  """

  use GenServer

  @type claim :: [atom() | {atom(), pos_integer() | :exclusive}]

  defmacro __using__(_opts) do
    quote do
      setup_all tags do
        AxonnTestKit.Shares.claim_tags(tags)
      end
    end
  end

  def start_link(opts) do
    GenServer.start_link(__MODULE__, Keyword.fetch!(opts, :resources),
      name: Keyword.get(opts, :name, __MODULE__)
    )
  end

  @doc """
  Claims `tags[:shares]` on the default server for the calling process, once:
  a module that uses both a claiming case template and this module holds one
  claim. `:ok` when there is none.
  """
  @spec claim_tags(map()) :: :ok
  def claim_tags(tags) do
    case {tags[:shares], Process.get(__MODULE__)} do
      {claim, _none} when claim in [nil, []] -> :ok
      {_claim, :claimed} -> :ok
      {claim, nil} ->
        :ok = claim(__MODULE__, claim)
        Process.put(__MODULE__, :claimed)
        :ok
    end
  end

  @doc "Blocks until `claim` is granted to the calling process on `server`."
  @spec claim(GenServer.server(), claim()) :: :ok
  def claim(server \\ __MODULE__, claim) do
    case GenServer.call(server, {:claim, List.wrap(claim)}, :infinity) do
      :ok -> :ok
      {:error, message} -> raise ArgumentError, message
    end
  end

  @doc "The units of each resource no claim holds on `server`."
  @spec free(GenServer.server()) :: %{atom() => non_neg_integer()}
  def free(server \\ __MODULE__), do: GenServer.call(server, :free)

  @doc "The declared resources and their capacities on `server`."
  @spec capacities(GenServer.server()) :: %{atom() => pos_integer()}
  def capacities(server \\ __MODULE__), do: GenServer.call(server, :capacities)

  @doc """
  `resources` with each capacity named in `spec` replaced, `spec` being
  `"name:n,name:n"` as `AXONN_TEST_SHARES` holds it.
  """
  @spec override(keyword(pos_integer()), String.t() | nil) :: keyword(pos_integer())
  def override(resources, spec) when spec in [nil, ""], do: resources

  def override(resources, spec) do
    spec
    |> String.split(",", trim: true)
    |> Enum.reduce(resources, fn pair, acc ->
      [name, n] = pair |> String.trim() |> String.split(":")
      Keyword.put(acc, String.to_existing_atom(name), String.to_integer(n))
    end)
  end

  @impl true
  def init(resources) do
    capacity = Map.new(resources)
    {:ok, %{capacity: capacity, free: capacity, holders: %{}, queue: :queue.new()}}
  end

  @impl true
  def handle_call(:capacities, _from, state), do: {:reply, state.capacity, state}
  def handle_call(:free, _from, state), do: {:reply, state.free, state}

  def handle_call({:claim, claim}, {pid, _} = from, state) do
    case units(claim, state.capacity) do
      {:ok, units} ->
        {:noreply, grant(%{state | queue: :queue.in({pid, from, units}, state.queue)})}

      {:error, _} = error ->
        {:reply, error, state}
    end
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    {held, holders} = Map.pop(state.holders, pid, [])
    free = Enum.reduce(held, state.free, fn units, free -> add(free, units) end)
    queue = :queue.filter(fn {waiting, _, _} -> waiting != pid end, state.queue)
    {:noreply, grant(%{state | free: free, holders: holders, queue: queue})}
  end

  defp grant(state) do
    with {{:value, {pid, from, units}}, rest} <- :queue.out(state.queue),
         true <- Enum.all?(units, fn {name, n} -> state.free[name] >= n end) do
      unless Map.has_key?(state.holders, pid), do: Process.monitor(pid)
      GenServer.reply(from, :ok)

      grant(%{
        state
        | queue: rest,
          free: add(state.free, Map.new(units, fn {name, n} -> {name, -n} end)),
          holders: Map.update(state.holders, pid, [units], &[units | &1])
      })
    else
      _ -> state
    end
  end

  defp add(free, units),
    do: Enum.reduce(units, free, fn {name, n}, acc -> Map.update!(acc, name, &(&1 + n)) end)

  defp units(claim, capacity) do
    units =
      Enum.reduce(claim, %{}, fn
        {name, :exclusive}, acc ->
          Map.put(acc, name, Map.get(capacity, name))

        {name, n}, acc when is_integer(n) and n > 0 ->
          Map.put(acc, name, min(n, Map.get(capacity, name, n)))

        name, acc when is_atom(name) ->
          Map.put_new(acc, name, 1)
      end)

    case Enum.reject(Map.keys(units), &Map.has_key?(capacity, &1)) do
      [] ->
        {:ok, units}

      unknown ->
        {:error,
         "undeclared shared resource #{Enum.map_join(unknown, ", ", &inspect/1)}; " <>
           "declared: #{capacity |> Map.keys() |> Enum.sort() |> Enum.map_join(", ", &inspect/1)}"}
    end
  end
end
