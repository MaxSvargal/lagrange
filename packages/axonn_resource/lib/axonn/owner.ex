defmodule Axonn.Owner do
  @moduledoc """
  The test a process runs as (`testing/FR-029`). Compiled for `:test`, the
  owner is found along `$callers`, `$ancestors` and the owner key a carrier
  put, and a process that finds one is registered under it so the test kit
  can drain or stop it when the test ends. Compiled for any other
  environment, the chain is the calling process and its `$callers`, and
  there is no owner.
  """

  if Mix.env() == :test do
    @table __MODULE__
    @key {__MODULE__, :owner}
    @limit 64

    @doc "The test the calling process runs as, or `nil`; registers the caller under it."
    @spec lookup() :: pid() | nil
    def lookup do
      cond do
        :ets.whereis(@table) == :undefined -> nil
        owner?(self()) -> self()
        true -> cached() || resolve()
      end
    end

    @doc "The processes whose dictionaries the calling process reads, nearest first."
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
    `drain: module`, the test kit calls `module.drain(owner)` at the owner's
    exit instead of stopping the process.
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

    @doc "The owner the process `pid` is registered under, or `nil`."
    @spec owner_of(pid()) :: pid() | nil
    def owner_of(pid) do
      case :ets.whereis(@table) != :undefined and :ets.lookup(@table, {:member, pid}) do
        [{_key, owner, _drain}] -> owner
        _absent -> nil
      end
    end

    defp owner?(pid), do: :ets.member(@table, {:owner, pid})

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
        true -> walk(rest ++ neighbours(pid), MapSet.put(seen, pid), left - 1)
      end
    end

    defp neighbours(pid) when pid == self() do
      dictionary_neighbours(Process.get())
    end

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
  else
    @doc "The calling process and its `$callers`, whose dictionaries it reads."
    @spec chain() :: [pid()]
    def chain, do: [self() | Process.get(:"$callers", [])]

    @doc "What a process started outside the caller's tree needs to run as the caller."
    @spec carry() :: [pid()]
    def carry, do: [self() | Process.get(:"$callers", [])]

    @doc "Runs the calling process as what `carry/0` returned."
    @spec adopt([pid()] | pid() | nil, keyword()) :: :ok
    def adopt(carried, opts \\ [])
    def adopt(nil, _opts), do: :ok
    def adopt(pid, opts) when is_pid(pid), do: adopt([pid], opts)

    def adopt(carried, _opts) when is_list(carried) do
      Process.put(:"$callers", Enum.uniq(Process.get(:"$callers", []) ++ carried))
      :ok
    end

    @doc false
    def owner_of(_pid), do: nil

    @doc false
    def lookup, do: nil
  end
end
