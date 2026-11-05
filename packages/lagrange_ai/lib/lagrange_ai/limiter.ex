defmodule LagrangeAi.Limiter do
  @moduledoc """
  How many messages a person may send in a sliding window: each key's send times, held by one process on this
  node, which counts each message in turn.
  """
  @moduledoc tier: :public

  use GenServer

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  @doc """
  Counts one message for `key` unless `limit` were already sent in the last
  `window` seconds; then answers when the next one may be sent.
  """
  @spec hit(term(), non_neg_integer(), pos_integer()) :: :ok | {:error, DateTime.t()}
  def hit(key, limit, window), do: GenServer.call(__MODULE__, {:hit, key, limit, window})

  @doc "Forgets every count."
  @spec clear() :: :ok
  def clear, do: GenServer.call(__MODULE__, :clear)

  @doc """
  A whole number read from the environment variable `name`, or `default`.
  `getenv` reads the variable.
  """
  @spec setting(String.t(), non_neg_integer(), (String.t() -> String.t() | nil)) ::
          non_neg_integer()
  def setting(name, default, getenv \\ &System.get_env/1) do
    case Integer.parse(String.trim(getenv.(name) || "")) do
      {value, ""} when value >= 0 -> value
      _unset_or_unreadable -> default
    end
  end

  @impl true
  def init(times), do: {:ok, times}

  @impl true
  def handle_call({:hit, key, limit, window}, _from, times) do
    now = System.system_time(:second)
    recent = times |> Map.get(key, []) |> Enum.filter(&(&1 > now - window))

    if length(recent) >= limit do
      oldest = Enum.min(recent, fn -> now end)
      {:reply, {:error, DateTime.from_unix!(oldest + window)}, Map.put(times, key, recent)}
    else
      {:reply, :ok, Map.put(times, key, [now | recent])}
    end
  end

  def handle_call(:clear, _from, _times), do: {:reply, :ok, %{}}
end
