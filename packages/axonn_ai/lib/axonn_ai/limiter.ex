defmodule AxonnAi.Limiter do
  @moduledoc """
  How many messages a person may send in a sliding window
  (`design/FR-342`): each key's send times, kept in memory on this node.
  """

  @table __MODULE__

  @doc """
  Counts one message for `key` unless `limit` were already sent in the last
  `window` seconds; then answers when the next one may be sent.
  """
  @spec hit(term(), non_neg_integer(), pos_integer()) :: :ok | {:error, DateTime.t()}
  def hit(key, limit, window) do
    now = System.system_time(:second)

    recent =
      case :ets.lookup(table(), key) do
        [{^key, times}] -> Enum.filter(times, &(&1 > now - window))
        [] -> []
      end

    if length(recent) >= limit do
      oldest = Enum.min(recent, fn -> now end)
      {:error, DateTime.from_unix!(oldest + window)}
    else
      :ets.insert(table(), {key, [now | recent]})
      :ok
    end
  end

  @doc "Forgets every count."
  def clear do
    :ets.delete_all_objects(table())
    :ok
  end

  @doc "A whole number read from the environment variable `name`, or `default`."
  @spec setting(String.t(), non_neg_integer()) :: non_neg_integer()
  def setting(name, default) do
    case Integer.parse(String.trim(System.get_env(name) || "")) do
      {value, ""} when value >= 0 -> value
      _unset_or_unreadable -> default
    end
  end

  defp table do
    if :ets.whereis(@table) == :undefined do
      parent = self()

      spawn(fn ->
        try do
          :ets.new(@table, [:named_table, :public, :set])
        rescue
          ArgumentError -> :already_there
        end

        send(parent, {@table, :ready})
        Process.sleep(:infinity)
      end)

      receive do
        {@table, :ready} -> :ok
      after
        1_000 -> :ok
      end
    end

    @table
  end
end
