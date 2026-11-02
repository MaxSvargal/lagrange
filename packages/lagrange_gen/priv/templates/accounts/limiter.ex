defmodule MyApp.Accounts.Limiter do
  @moduledoc """
  Slows password guessing: past 5 attempts for one email, or 20 from one
  address, in a window, the next attempt says how long to wait. Nothing
  is locked.
  """

  use GenServer

  @table __MODULE__
  @limits %{email: 5, address: 20}

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Counts an attempt against each of `keys`: `:ok`, or `{:wait, seconds}` and nothing counted."
  def hit(keys) do
    now = now()
    counted = Enum.map(keys, &count(&1, now))

    case counted |> Enum.map(&wait(&1, now)) |> Enum.max(fn -> 0 end) do
      0 ->
        :ok

      seconds ->
        refund(keys)
        {:wait, seconds}
    end
  end

  @doc "Takes back the attempt `hit/1` counted against each of `keys`."
  def refund(keys) do
    for key <- keys, do: :ets.update_counter(@table, key, {2, -1, 0, 0}, {key, 0, now()})
    :ok
  end

  @doc "Forgets the attempts counted against `key`."
  def forget(key), do: :ets.delete(@table, key)

  def clear, do: :ets.delete_all_objects(@table)

  def message(seconds),
    do:
      "Too many attempts. Try again in #{seconds} #{if seconds == 1, do: "second", else: "seconds"}."

  @impl true
  def init(nil) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    {:ok, nil}
  end

  defp count({kind, _value} = key, now) do
    since = now - window()

    :ets.select_replace(@table, [
      {{key, :_, :"$1"}, [{:"=<", :"$1", since}], [{{{:const, key}, 0, now}}]}
    ])

    count = :ets.update_counter(@table, key, {2, 1}, {key, 0, now})
    [{^key, _count, started}] = :ets.lookup(@table, key)
    {count > :erlang.map_get(kind, @limits), started}
  end

  defp wait({false, _started}, _now), do: 0
  defp wait({true, started}, now), do: max(div(started + window() - now + 999, 1000), 1)

  defp window, do: Keyword.get(Application.get_env(:my_app, __MODULE__, []), :window_ms, 60_000)

  defp now, do: System.monotonic_time(:millisecond)
end
