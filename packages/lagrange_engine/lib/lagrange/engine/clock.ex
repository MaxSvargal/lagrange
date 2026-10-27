defmodule Lagrange.Engine.Clock do
  @moduledoc """
  The engine's clock (`agents/FR-464`, `testing/FR-009`): what time it is and
  how much has elapsed, for every engine module that reads either. Bound per
  process like the engine's other ports, so a test moves time with
  `Lagrange.Engine.Clock.Fake`. Compiled for `:test`, a clock the test froze
  with the test kit's `LagrangeTestKit.Clock` is read when no fake is bound.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Binding

  @callback now() :: DateTime.t()
  @callback monotonic_time(System.time_unit()) :: integer()

  @doc "Now, by the clock bound to this process or its callers, else the system's."
  @spec now() :: DateTime.t()
  def now do
    case Binding.lookup({Binding, :clock}) do
      nil -> unbound_now()
      clock -> clock.now()
    end
  end

  @doc "The monotonic time in `unit`, by the clock bound to this process or its callers, else the system's."
  @spec monotonic_time(System.time_unit()) :: integer()
  def monotonic_time(unit \\ :native) do
    case Binding.lookup({Binding, :clock}) do
      nil -> unbound_monotonic(unit)
      clock -> clock.monotonic_time(unit)
    end
  end

  @doc "`ms` milliseconds after now."
  @spec in_ms(integer()) :: DateTime.t()
  def in_ms(ms), do: DateTime.add(now(), ms, :millisecond)

  @doc "Whether a clock other than the system's is bound to this process or its callers."
  @spec bound?() :: boolean()
  def bound?, do: not is_nil(Binding.lookup({Binding, :clock})) or frozen?()

  if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Clock) do
    defp unbound_now, do: LagrangeTestKit.Clock.current() || DateTime.utc_now()

    defp unbound_monotonic(unit),
      do: LagrangeTestKit.Clock.monotonic(unit) || System.monotonic_time(unit)

    defp frozen?, do: not is_nil(LagrangeTestKit.Clock.current())
  else
    defp unbound_now, do: DateTime.utc_now()
    defp unbound_monotonic(unit), do: System.monotonic_time(unit)
    defp frozen?, do: false
  end
end

defmodule Lagrange.Engine.Clock.Fake do
  @moduledoc """
  A clock that stands still until `advance/1` moves it (`agents/FR-464`).
  Bound to the calling process by `bind/1`; the processes it starts read it
  through `Lagrange.Owner.chain/0`. Its monotonic time starts at the system's when bound
  and moves only with `advance/1`.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Engine.Clock

  alias Lagrange.Engine.Binding

  @key {__MODULE__, :agent}

  @doc "Binds a fake clock to the calling process, frozen at `at`."
  @spec bind(DateTime.t()) :: :ok
  def bind(at \\ DateTime.utc_now()) do
    base = System.monotonic_time(:microsecond)
    {:ok, agent} = Agent.start_link(fn -> {at, base} end)
    Process.put(@key, agent)
    Process.put({Binding, :clock}, __MODULE__)
    :ok
  end

  @doc "Whether a fake clock is bound to this process or its callers."
  @spec bound?() :: boolean()
  def bound?, do: not is_nil(agent())

  @doc "Moves the bound clock `ms` milliseconds on."
  @spec advance(non_neg_integer()) :: DateTime.t()
  def advance(ms) do
    Agent.get_and_update(agent!(), fn {at, mono} ->
      later = DateTime.add(at, ms, :millisecond)
      {later, {later, mono + ms * 1_000}}
    end)
  end

  @impl true
  def now, do: Agent.get(agent!(), &elem(&1, 0))

  @impl true
  def monotonic_time(unit \\ :native) do
    micros = Agent.get(agent!(), &elem(&1, 1))
    System.convert_time_unit(micros, :microsecond, unit)
  end

  defp agent! do
    agent() || raise "no Lagrange.Engine.Clock.Fake is bound to this process"
  end

  defp agent, do: Binding.lookup(@key)
end
