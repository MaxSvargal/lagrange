defmodule LagrangeTestKit.Shares do
  @moduledoc """
  The resources async test modules share, each held to its capacity
  (`testing/FR-027`). A claim names resources as `:name` (one unit),
  `name: n` or `name: :exclusive` (the whole capacity); it is granted whole,
  and held until its holder exits. The first waiting claim that fits is
  granted, except on a resource an earlier waiting claim takes whole.

  A resource declared `{:machine, n}` holds `n` units across every run on the
  machine (`testing/FR-066`): unit `i` is the directory `<root>/<name>/<i>`
  holding its run's OS pid, and a unit whose run is gone is free. It refuses
  `:exclusive` (`testing/FR-937`): every unit free at once may never happen while
  other runs hold them. The kit's hook refuses the declaration as the module
  loads, whichever tier runs, and the server refuses the claim.

  `use LagrangeTestKit.Shares` claims the module's `shares:` moduletag in
  `setup_all`; a case template calls `claim_tags/1` there to do the same.
  """
  @moduledoc tier: :extension

  use GenServer

  @type claim :: [atom() | {atom(), pos_integer() | :exclusive}]

  @retry_ms 500
  @unwritten_ms 10_000

  defmacro __using__(_opts) do
    quote do
      @before_compile LagrangeTestKit.Shares

      setup_all tags do
        LagrangeTestKit.Shares.claim_tags(tags)
      end
    end
  end

  @doc false
  def __before_compile__(env) do
    if Process.whereis(__MODULE__) do
      for tag <- env.module |> Module.get_attribute(:moduletag, []) |> Enum.flat_map(&List.wrap/1),
          {:shares, claim} <- [tag] do
        case GenServer.call(__MODULE__, {:check, List.wrap(claim)}) do
          :ok -> :ok
          {:error, message} -> raise ArgumentError, "#{inspect(env.module)}: #{message}"
        end
      end
    end

    nil
  end

  @doc """
  Starts a server over `resources:`. `machine_root:` is where machine-wide
  units live: `$LAGRANGE_TEST_SHARES_ROOT`, else `lagrange-test-shares` in the user's
  cache directory, which a run's private `TMPDIR` does not move.
  """
  def start_link(opts) do
    GenServer.start_link(
      __MODULE__,
      {Keyword.fetch!(opts, :resources), Keyword.get_lazy(opts, :machine_root, &machine_root/0)},
      name: Keyword.get(opts, :name, __MODULE__)
    )
  end

  defp machine_root do
    case System.get_env("LAGRANGE_TEST_SHARES_ROOT") do
      root when root in [nil, ""] -> :filename.basedir(:user_cache, "lagrange-test-shares")
      root -> root
    end
  end

  @doc """
  Claims `tags[:shares]` on the default server for the calling process, once:
  a module that uses both a claiming case template and this module holds one
  claim. `:ok` when there is none.
  """
  @spec claim_tags(map()) :: :ok
  def claim_tags(tags) do
    case {tags[:shares], Process.get(__MODULE__)} do
      {claim, _none} when claim in [nil, []] ->
        :ok

      {_claim, :claimed} ->
        :ok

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
  `"name:n,name:n"` as `LAGRANGE_TEST_SHARES` holds it. A machine-wide resource
  stays machine-wide.
  """
  @spec override(keyword(), String.t() | nil) :: keyword()
  def override(resources, spec) when spec in [nil, ""], do: resources

  def override(resources, spec) do
    spec
    |> String.split(",", trim: true)
    |> Enum.reduce(resources, fn pair, acc ->
      [name, n] = pair |> String.trim() |> String.split(":")
      name = String.to_existing_atom(name)
      n = String.to_integer(n)

      case acc[name] do
        {:machine, _} -> Keyword.put(acc, name, {:machine, n})
        _ -> Keyword.put(acc, name, n)
      end
    end)
  end

  @impl true
  def init({resources, root}) do
    Process.flag(:trap_exit, true)

    capacity =
      Map.new(resources, fn
        {name, {:machine, n}} -> {name, n}
        {name, n} -> {name, n}
      end)

    machine = for {name, {:machine, n}} <- resources, into: %{}, do: {name, n}

    {:ok,
     %{
       capacity: capacity,
       free: capacity,
       holders: %{},
       units: %{},
       queue: :queue.new(),
       machine: machine,
       root: root,
       retry: false
     }}
  end

  @impl true
  def handle_call(:capacities, _from, state), do: {:reply, state.capacity, state}
  def handle_call(:free, _from, state), do: {:reply, state.free, state}

  def handle_call({:check, claim}, _from, state),
    do: {:reply, machine_whole_claim(claim, state.machine), state}

  def handle_call({:claim, claim}, {pid, _} = from, state) do
    with :ok <- machine_whole_claim(claim, state.machine),
         {:ok, units} <- units(claim, state.capacity) do
      {:noreply, grant(%{state | queue: :queue.in({pid, from, units}, state.queue)})}
    else
      {:error, _} = error -> {:reply, error, state}
    end
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    {held, holders} = Map.pop(state.holders, pid, [])
    {dirs, units} = Map.pop(state.units, pid, [])
    Enum.each(dirs, &File.rm_rf/1)
    free = Enum.reduce(held, state.free, fn units, free -> add(free, units) end)
    queue = :queue.filter(fn {waiting, _, _} -> waiting != pid end, state.queue)
    {:noreply, grant(%{state | free: free, holders: holders, units: units, queue: queue})}
  end

  def handle_info(:retry, state), do: {:noreply, grant(%{state | retry: false})}
  def handle_info({:EXIT, _pid, _reason}, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, state) do
    state.units |> Map.values() |> List.flatten() |> Enum.each(&File.rm_rf/1)
  end

  defp grant(state) do
    {waiting, state, _reserved} =
      state.queue
      |> :queue.to_list()
      |> Enum.reduce({[], state, MapSet.new()}, fn {_pid, _from, units} = claim,
                                                   {waiting, state, reserved} ->
        case try_grant(claim, state, reserved) do
          {:ok, state} -> {waiting, state, reserved}
          {:wait, state} -> {[claim | waiting], state, reserve(reserved, units, state)}
        end
      end)

    %{state | queue: :queue.from_list(Enum.reverse(waiting))}
  end

  defp try_grant({pid, from, units}, state, reserved) do
    with false <- Enum.any?(units, fn {name, _n} -> MapSet.member?(reserved, name) end),
         true <- Enum.all?(units, fn {name, n} -> state.free[name] >= n end),
         {:ok, dirs} <- take_machine(units, state) do
      unless Map.has_key?(state.holders, pid), do: Process.monitor(pid)
      GenServer.reply(from, :ok)

      {:ok,
       %{
         state
         | free: add(state.free, Map.new(units, fn {name, n} -> {name, -n} end)),
           holders: Map.update(state.holders, pid, [units], &[units | &1]),
           units: Map.update(state.units, pid, dirs, &(dirs ++ &1))
       }}
    else
      :taken -> {:wait, schedule_retry(state)}
      _ -> {:wait, state}
    end
  end

  defp reserve(reserved, units, state) do
    for {name, n} <- units, n == state.capacity[name], into: reserved, do: name
  end

  defp schedule_retry(%{retry: true} = state), do: state

  defp schedule_retry(state) do
    Process.send_after(self(), :retry, @retry_ms)
    %{state | retry: true}
  end

  defp take_machine(units, state) do
    Enum.reduce_while(units, {:ok, []}, fn {name, n}, {:ok, taken} ->
      case Map.fetch(state.machine, name) do
        :error ->
          {:cont, {:ok, taken}}

        {:ok, capacity} ->
          case take_units(Path.join(state.root, to_string(name)), capacity, n) do
            {:ok, dirs} ->
              {:cont, {:ok, dirs ++ taken}}

            :taken ->
              Enum.each(taken, &File.rm_rf/1)
              {:halt, :taken}
          end
      end
    end)
  end

  defp take_units(dir, capacity, n) do
    File.mkdir_p!(dir)

    dirs =
      Enum.reduce_while(0..(capacity - 1), [], fn i, acc ->
        if length(acc) == n do
          {:halt, acc}
        else
          unit = Path.join(dir, Integer.to_string(i))
          {:cont, if(take_unit(unit), do: [unit | acc], else: acc)}
        end
      end)

    if length(dirs) == n do
      {:ok, dirs}
    else
      Enum.each(dirs, &File.rm_rf/1)
      :taken
    end
  end

  defp take_unit(unit) do
    case File.mkdir(unit) do
      :ok ->
        File.write!(Path.join(unit, "pid"), System.pid())
        true

      {:error, :eexist} ->
        if stale?(unit) do
          File.rm_rf(unit)
          take_unit_once(unit)
        else
          false
        end
    end
  end

  defp take_unit_once(unit) do
    case File.mkdir(unit) do
      :ok ->
        File.write!(Path.join(unit, "pid"), System.pid())
        true

      {:error, _} ->
        false
    end
  end

  defp stale?(unit) do
    case File.read(Path.join(unit, "pid")) do
      {:ok, pid} ->
        case Integer.parse(String.trim(pid)) do
          {pid, ""} -> not LagrangeTestKit.Database.os_pid_alive?(pid)
          _ -> true
        end

      {:error, _} ->
        case File.stat(unit, time: :posix) do
          {:ok, %{mtime: mtime}} -> System.os_time(:second) - mtime > div(@unwritten_ms, 1000)
          {:error, _} -> false
        end
    end
  end

  defp add(free, units),
    do: Enum.reduce(units, free, fn {name, n}, acc -> Map.update!(acc, name, &(&1 + n)) end)

  defp machine_whole_claim(claim, machine) do
    case for {name, :exclusive} <- claim, is_map_key(machine, name), do: name do
      [] ->
        :ok

      names ->
        {:error,
         "shares: #{Enum.map_join(names, ", ", &"#{&1}: :exclusive")} is refused: " <>
           "#{Enum.map_join(names, ", ", &inspect/1)} is machine-wide, so a whole claim waits " <>
           "for every unit on the machine at once and starves. Claim a number of units."}
    end
  end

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
