defmodule LagrangeTestKit.Owner do
  @moduledoc """
  The test a process runs as (`testing/FR-029`). `open/2` makes a process an
  owner; `lookup/0` finds it along `$callers`, `$ancestors` and the owner key
  a carrier put, and registers the caller under it; `close/1` drains or stops
  what registered under it, logging each process it stopped. `value/1` reads
  a test's overlay along the same chain. `as/2` runs one call of a process
  the application started as the test that made it; `allow/3` lends such a
  process to a test until the test exits.
  """
  @moduledoc tier: :public

  require Logger

  @table __MODULE__
  @key {__MODULE__, :owner}
  @limit 64
  @handler {__MODULE__, :oban_job_start}
  @grace 20

  @doc "The test the calling process runs as, or `nil`; registers the caller under it."
  @spec lookup() :: pid() | nil
  def lookup do
    cond do
      :ets.whereis(@table) == :undefined -> nil
      owner?(self()) -> self()
      lent = lent_to(self()) -> lent
      true -> cached() || resolve()
    end
  end

  @doc """
  Lends the running process `target`, a pid or a name, to `owner` until it
  exits (`testing/FR-1465`): `lookup/0` in it, and in what it starts,
  returns `owner`, and it is allowed on each repo where `owner` holds a
  sandbox connection. A process another live test holds is lent once that
  test exits; still held after `timeout:` (15 s scaled by the host load, `testing/FR-1486`),
  it raises. `close/1`
  releases it and does not stop it.
  """
  @spec allow(pid() | GenServer.name(), pid(), keyword()) :: :ok
  def allow(target, owner \\ self(), opts \\ []) when is_pid(owner) do
    pid =
      GenServer.whereis(target) ||
        raise ArgumentError, "no running process is registered as #{inspect(target)}"

    ensure_table()

    deadline =
      System.monotonic_time(:millisecond) +
        Keyword.get_lazy(opts, :timeout, fn -> LagrangeTestKit.Load.scale(15_000) end)

    lend(pid, owner, deadline)
    Enum.each(LagrangeTestKit.Queries.repos(), &allow_repo(&1, owner, pid))
  end

  defp lend(pid, owner, deadline) do
    case :ets.lookup(@table, {:lent, pid}) do
      [{_key, ^owner}] ->
        :ok

      [{_key, holder} = row] ->
        if owner?(holder) and Process.alive?(holder) do
          await(holder, pid, owner, deadline)
        else
          :ets.delete_object(@table, row)
        end

        lend(pid, owner, deadline)

      [] ->
        if :ets.insert_new(@table, {{:lent, pid}, owner}),
          do: :ok,
          else: lend(pid, owner, deadline)
    end
  end

  defp await(holder, pid, owner, deadline) do
    ref = Process.monitor(holder)

    receive do
      {:DOWN, ^ref, :process, ^holder, _reason} -> :ok
    after
      max(deadline - System.monotonic_time(:millisecond), 0) ->
        Process.demonitor(ref, [:flush])

        raise ArgumentError,
              "#{inspect(pid)} is lent to #{name_of(holder)}, which still runs; " <>
                "#{name_of(owner)} cannot borrow it"
    end
  end

  defp allow_repo(repo, owner, pid) do
    if repo in Ecto.Repo.all_running() and repo.config()[:pool] == Ecto.Adapters.SQL.Sandbox do
      case Ecto.Adapters.SQL.Sandbox.allow(repo, owner, pid, unallow_existing: true) do
        :ok -> :ok
        :not_found -> :ok
        {:already, _kind} -> :ok
      end
    end

    :ok
  end

  defp lent_to(pid) do
    case :ets.lookup(@table, {:lent, pid}) do
      [{_key, owner}] -> if owner?(owner), do: owner
      [] -> nil
    end
  end

  @doc "The calling process, its callers, its ancestors and its owner."
  @spec chain() :: [pid()]
  def chain do
    [self() | Process.get(:"$callers", [])]
    |> Enum.concat(Enum.flat_map(Process.get(:"$ancestors", []), &pid/1))
    |> Enum.concat(List.wrap(lookup()))
    |> Enum.uniq()
  end

  @doc "What a process started outside the caller's tree needs to run as the caller."
  @spec carry() :: [pid()]
  def carry do
    Enum.uniq([self() | Process.get(:"$callers", [])] ++ List.wrap(lookup()))
  end

  @doc """
  Runs the calling process as what `carry/0` returned, or as `owner`. With
  `drain: module`, `close/1` calls `module.drain(owner)` at the owner's exit
  instead of stopping the process.
  """
  @spec adopt([pid()] | pid() | nil, keyword()) :: :ok
  def adopt(carried, opts \\ [])

  def adopt(nil, _opts), do: :ok

  def adopt(owner, opts) when is_pid(owner), do: adopt([owner], opts)

  def adopt(carried, opts) when is_list(carried) do
    callers = Process.get(:"$callers", [])
    Process.put(:"$callers", Enum.uniq(callers ++ carried))
    Process.delete(@key)

    case lookup() do
      nil -> :ok
      owner -> register(owner, Keyword.get(opts, :drain))
    end
  end

  @doc """
  Runs `fun` in the calling process as `caller` and the test it runs as
  (`testing/FR-082`): for the call, `chain/0`, configuration overrides and
  the SQL sandbox resolve to `caller` first. Restored after `fun` returns or
  raises; nothing is registered under the test.
  """
  @spec as(pid(), (-> result)) :: result when result: term()
  def as(caller, fun) when is_pid(caller) and is_function(fun, 0) do
    callers = Process.get(:"$callers")
    cached = Process.get(@key)
    pushed = [caller | callers_of(caller)]
    Process.put(:"$callers", Enum.uniq(pushed ++ List.wrap(callers)))

    case owner_for(caller, pushed) do
      nil -> Process.delete(@key)
      owner -> Process.put(@key, owner)
    end

    try do
      fun.()
    after
      restore(:"$callers", callers)
      restore(@key, cached)
    end
  end

  defp callers_of(pid) do
    case Process.info(pid, {:dictionary, :"$callers"}) do
      {{:dictionary, :"$callers"}, pids} when is_list(pids) -> pids
      _none -> []
    end
  end

  defp owner_for(caller, pushed) do
    cond do
      :ets.whereis(@table) == :undefined -> nil
      owner = owner_of(caller) -> owner
      true -> Enum.find(pushed, &owner?/1)
    end
  end

  defp restore(key, nil), do: Process.delete(key)
  defp restore(key, value), do: Process.put(key, value)

  @doc "The owner the process `pid` is registered under, or `nil`."
  @spec owner_of(pid()) :: pid() | nil
  def owner_of(pid) do
    case :ets.whereis(@table) != :undefined and :ets.lookup(@table, {:member, pid}) do
      [{_key, owner, _drain}] -> owner
      _absent -> nil
    end
  end

  @doc "`{:ok, value}` under `key` in the calling process or the nearest along `chain/0`, else `:error`."
  @spec value(term(), [pid() | nil]) :: {:ok, term()} | :error
  def value(key, extra \\ []) do
    case Process.get(key, @key) do
      @key -> chain() |> tl() |> Enum.concat(extra) |> Enum.find_value(:error, &read(&1, key))
      found -> {:ok, found}
    end
  end

  defp read(pid, key) when is_pid(pid) do
    case Process.info(pid, {:dictionary, key}) do
      {{:dictionary, ^key}, :undefined} -> nil
      {{:dictionary, ^key}, value} -> {:ok, value}
      nil -> nil
    end
  end

  defp read(_name, _key), do: nil

  @doc false
  @spec start(map()) :: :ok
  def start(tags) do
    owner = self()
    :ok = open(owner, name(tags))
    ExUnit.Callbacks.on_exit({__MODULE__, owner}, fn -> close(owner) end)
    _state = LagrangeTestKit.State.setup(tags)
    :ok
  end

  @doc "Makes `owner` an owner named `name`."
  @spec open(pid(), String.t()) :: :ok
  def open(owner, name) when is_pid(owner) do
    ensure_table()
    attach()
    :ets.insert(@table, {{:owner, owner}, name})
    :ok
  end

  @doc """
  Calls `drain/1` with `owner` on each drain module registered under it,
  stops each other process still registered, or carrying `owner` among its
  `$callers`, and alive with one log line, and forgets the owner.
  """
  @spec close(pid()) :: :ok
  def close(owner) do
    if :ets.whereis(@table) != :undefined do
      name = name_of(owner)
      registered = registered(owner)

      registered
      |> Enum.map(fn {_pid, drain} -> drain end)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.each(&drain(&1, owner))

      registered
      |> Enum.map(fn {pid, _drain} -> pid end)
      |> Enum.concat(started_by(owner))
      |> Enum.uniq()
      |> settle()
      |> Enum.each(&stop(&1, name))

      for {pid, _drain} <- registered, do: :ets.delete(@table, {:member, pid})
      :ets.match_delete(@table, {{:lent, :_}, owner})
      :ets.delete(@table, {:owner, owner})
    end

    :ok
  end

  @doc false
  @spec members(pid()) :: [pid()]
  def members(owner), do: Enum.map(registered(owner), fn {pid, _drain} -> pid end)

  @doc false
  def handle_event(_event, _measurements, %{job: %{meta: %{} = meta}}, _config) do
    case meta["lagrange_owner"] || meta["axonn_owner"] do
      text when is_binary(text) ->
        owner = text |> String.to_charlist() |> :erlang.list_to_pid()
        if Process.alive?(owner), do: adopt(owner)

      _none ->
        :ok
    end
  rescue
    ArgumentError -> :ok
  end

  def handle_event(_event, _measurements, _metadata, _config), do: :ok

  defp owner?(pid), do: :ets.member(@table, {:owner, pid})

  defp started_by(owner) do
    for pid <- Process.list(),
        pid != self(),
        {:dictionary, dictionary} <- [Process.info(pid, :dictionary)],
        owner in Keyword.get(dictionary, :"$callers", []),
        do: pid
  end

  defp cached do
    case Process.get(@key) do
      owner when is_pid(owner) -> if owner?(owner), do: owner
      _absent -> nil
    end
  end

  defp resolve do
    case walk(neighbours(self()), MapSet.new([self()]), @limit) do
      nil ->
        nil

      owner ->
        join(owner)
        owner
    end
  end

  defp walk([], _seen, _left), do: nil
  defp walk(_queue, _seen, 0), do: nil

  defp walk([pid | rest], seen, left) do
    cond do
      MapSet.member?(seen, pid) -> walk(rest, seen, left)
      owner?(pid) -> pid
      lent = lent_to(pid) -> lent
      true -> walk(rest ++ neighbours(pid), MapSet.put(seen, pid), left - 1)
    end
  end

  defp neighbours(pid) when pid == self(), do: dictionary_neighbours(Process.get())

  defp neighbours(pid) do
    case Process.info(pid, :dictionary) do
      {:dictionary, dictionary} -> dictionary_neighbours(dictionary)
      nil -> []
    end
  end

  defp dictionary_neighbours(dictionary) do
    owner = for {@key, pid} <- dictionary, is_pid(pid), do: pid
    callers = for {:"$callers", pids} <- dictionary, pid <- pids, do: pid
    ancestors = for {:"$ancestors", names} <- dictionary, name <- names, pid <- pid(name), do: pid
    Enum.filter(owner ++ callers ++ ancestors, &is_pid/1)
  end

  defp pid(pid) when is_pid(pid), do: [pid]

  defp pid(name) when is_atom(name) do
    case Process.whereis(name) do
      nil -> []
      pid -> [pid]
    end
  end

  defp pid(_name), do: []

  defp join(owner) do
    Process.put(@key, owner)
    callers = Process.get(:"$callers", [])
    unless owner in callers, do: Process.put(:"$callers", callers ++ [owner])
    register(owner, nil)
  end

  defp register(owner, drain) when owner != self() do
    Process.put(@key, owner)

    case {drain, :ets.lookup(@table, {:member, self()})} do
      {nil, [{_key, ^owner, _drain}]} -> :ok
      _new -> :ets.insert(@table, {{:member, self()}, owner, drain})
    end

    :ok
  end

  defp register(_self, _drain), do: :ok

  defp name(tags), do: "#{inspect(tags[:module])} #{tags[:test]}"

  defp name_of(owner) do
    case :ets.lookup(@table, {:owner, owner}) do
      [{_key, name}] -> name
      [] -> inspect(owner)
    end
  end

  defp registered(owner) do
    if :ets.whereis(@table) == :undefined,
      do: [],
      else: :ets.select(@table, [{{{:member, :"$1"}, owner, :"$2"}, [], [{{:"$1", :"$2"}}]}])
  end

  defp drain(module, owner) do
    module.drain(owner)
  rescue
    error -> Logger.warning("#{inspect(module)}.drain/1 failed: #{Exception.message(error)}")
  catch
    :exit, reason -> Logger.warning("#{inspect(module)}.drain/1 exited: #{inspect(reason)}")
  end

  defp settle(pids) do
    alive = Enum.filter(pids, &Process.alive?/1)
    refs = Map.new(alive, &{Process.monitor(&1), &1})
    deadline = System.monotonic_time(:millisecond) + @grace
    left = await_down(refs, deadline)
    Enum.each(Map.keys(refs), &Process.demonitor(&1, [:flush]))
    Map.values(left)
  end

  # The processes still up at `deadline`; at once when none is left to wait for.
  defp await_down(refs, _deadline) when map_size(refs) == 0, do: refs

  defp await_down(refs, deadline) do
    left = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {:DOWN, ref, :process, _pid, _reason} when is_map_key(refs, ref) ->
        await_down(Map.delete(refs, ref), deadline)
    after
      left -> refs
    end
  end

  defp stop(pid, name) do
    module = module_of(pid)

    if Process.alive?(pid) do
      halt(pid)

      Logger.warning(
        "#{inspect(module)} #{inspect(pid)} was still running when #{name} ended; stopped"
      )
    end
  end

  defp halt(pid) do
    ref = Process.monitor(pid)

    try do
      :proc_lib.stop(pid, :shutdown, 1_000)
    catch
      :exit, _reason -> Process.exit(pid, :kill)
    end

    receive do
      {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
    after
      1_000 -> Process.exit(pid, :kill)
    end
  end

  defp module_of(pid) do
    case Process.info(pid, [:dictionary, :initial_call]) do
      [dictionary: dictionary, initial_call: initial] ->
        case List.keyfind(dictionary, :"$initial_call", 0) do
          {_key, {module, _function, _arity}} -> module
          nil -> elem(initial, 0)
        end

      nil ->
        :unknown
    end
  end

  defp ensure_table do
    if :ets.whereis(@table) == :undefined do
      caller = self()

      {holder, ref} =
        spawn_monitor(fn ->
          try do
            :ets.new(@table, [
              :named_table,
              :public,
              :set,
              read_concurrency: true,
              write_concurrency: true
            ])

            send(caller, {__MODULE__, :table, self()})
            hold()
          rescue
            ArgumentError -> :ok
          end
        end)

      receive do
        {__MODULE__, :table, ^holder} -> :ok
        {:DOWN, ^ref, :process, ^holder, _reason} -> :ok
      end

      Process.demonitor(ref, [:flush])
    end

    :ok
  end

  defp hold do
    receive do
      _message -> hold()
    end
  end

  defp attach do
    case :telemetry.attach(@handler, [:oban, :job, :start], &__MODULE__.handle_event/4, nil) do
      :ok -> :ok
      {:error, :already_exists} -> :ok
    end
  end
end
