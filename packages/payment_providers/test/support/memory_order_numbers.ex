defmodule PaymentProviders.Test.MemoryOrderNumbers do
  @moduledoc """
  An `PaymentProviders.OrderNumbers` source held in one process, for tests:
  numbers drawn at random over the whole range, retired ones kept so they
  are never drawn again.
  """

  @behaviour PaymentProviders.OrderNumbers

  use Agent

  @max 2_147_483_647

  def start_link(_opts \\ []),
    do: Agent.start_link(fn -> %{current: %{}, held: MapSet.new()} end, name: __MODULE__)

  @impl true
  def number(key) do
    Agent.get_and_update(__MODULE__, fn state ->
      case state.current do
        %{^key => {n, taken_at}} ->
          {{:ok, n, {:existing, taken_at}}, state}

        _none ->
          {n, state} = take(state, key)
          {{:ok, n, :new}, state}
      end
    end)
  end

  @impl true
  def renumber(key) do
    Agent.get_and_update(__MODULE__, fn state ->
      {n, state} = take(state, key)
      {{:ok, n}, state}
    end)
  end

  defp take(state, key) do
    n = draw(state.held)
    taken = %{state | current: Map.put(state.current, key, {n, DateTime.utc_now()})}
    {n, %{taken | held: MapSet.put(state.held, n)}}
  end

  defp draw(held) do
    n = :rand.uniform(@max)
    if MapSet.member?(held, n), do: draw(held), else: n
  end
end
