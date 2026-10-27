defmodule LagrangeTestKit.Clock do
  @moduledoc """
  Time for one test (`testing/FR-056`): `freeze/1` stops the clock a
  product's clock reader returns in the test and the processes it starts,
  and `advance/1` moves it. The node's clock is never touched, and a test
  that froze nothing reads the system's.
  """

  @key {__MODULE__, :agent}

  @doc "Freezes the calling test's clock at `at`, now when omitted. Returns `at`."
  @spec freeze(DateTime.t()) :: DateTime.t()
  def freeze(at \\ DateTime.utc_now()) do
    case Process.get(@key) do
      nil ->
        base = System.monotonic_time(:microsecond)
        {:ok, agent} = Agent.start_link(fn -> {at, base} end)
        Process.put(@key, agent)

      agent ->
        Agent.update(agent, fn {_at, mono} -> {at, mono} end)
    end

    at
  end

  @doc "Moves the frozen clock `ms` milliseconds on and returns the new now."
  @spec advance(non_neg_integer()) :: DateTime.t()
  def advance(ms) when is_integer(ms) and ms >= 0 do
    Agent.get_and_update(agent!(), fn {at, mono} ->
      later =
        if rem(ms, 1_000) == 0,
          do: DateTime.add(at, div(ms, 1_000), :second),
          else: DateTime.add(at, ms, :millisecond)

      {later, {later, mono + ms * 1_000}}
    end)
  end

  @doc false
  @spec current() :: DateTime.t() | nil
  def current do
    case agent() do
      nil -> nil
      agent -> Agent.get(agent, &elem(&1, 0))
    end
  end

  @doc false
  @spec monotonic(System.time_unit()) :: integer() | nil
  def monotonic(unit) do
    case agent() do
      nil -> nil
      agent -> System.convert_time_unit(Agent.get(agent, &elem(&1, 1)), :microsecond, unit)
    end
  end

  defp agent! do
    agent() || raise ArgumentError, "the clock is not frozen; call freeze/1 first"
  end

  defp agent do
    case LagrangeTestKit.Owner.value(@key) do
      {:ok, agent} -> if Process.alive?(agent), do: agent
      :error -> nil
    end
  end
end
