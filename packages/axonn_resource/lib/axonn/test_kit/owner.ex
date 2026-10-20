if Mix.env() == :test do
  defmodule Axonn.TestKit.Owner do
    @moduledoc """
    The owner record of one test (`testing/FR-029`): `open/2` makes a process
    an owner that `Axonn.Owner.lookup/0` finds, and `close/1` drains or stops
    what registered under it, logging each process it stopped.
    """

    require Logger

    @table Axonn.Owner
    @handler {__MODULE__, :oban_job_start}
    @grace 20

    @doc false
    @spec start(map()) :: :ok
    def start(tags) do
      owner = self()
      :ok = open(owner, name(tags))
      ExUnit.Callbacks.on_exit({__MODULE__, owner}, fn -> close(owner) end)
      _state = Axonn.TestKit.State.setup(tags)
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
    stops each other process still registered and alive with one log line,
    and forgets the owner.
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
        |> settle()
        |> Enum.each(&stop(&1, name))

        for {pid, _drain} <- registered, do: :ets.delete(@table, {:member, pid})
        :ets.delete(@table, {:owner, owner})
      end

      :ok
    end

    @doc false
    @spec members(pid()) :: [pid()]
    def members(owner), do: Enum.map(registered(owner), fn {pid, _drain} -> pid end)

    @doc false
    def handle_event(_event, _measurements, %{job: %{meta: %{"axonn_owner" => text}}}, _config)
        when is_binary(text) do
      owner = text |> String.to_charlist() |> :erlang.list_to_pid()
      if Process.alive?(owner), do: Axonn.Owner.adopt(owner)
    rescue
      ArgumentError -> :ok
    end

    def handle_event(_event, _measurements, _metadata, _config), do: :ok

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
      gone = await_down(refs, deadline, MapSet.new())
      Enum.each(Map.keys(refs), &Process.demonitor(&1, [:flush]))
      Enum.reject(alive, &MapSet.member?(gone, &1))
    end

    defp await_down(refs, _deadline, gone) when map_size(refs) == map_size(gone), do: gone

    defp await_down(refs, deadline, gone) do
      left = max(deadline - System.monotonic_time(:millisecond), 0)

      receive do
        {:DOWN, ref, :process, pid, _reason} when is_map_key(refs, ref) ->
          await_down(refs, deadline, MapSet.put(gone, pid))
      after
        left -> gone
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
end
