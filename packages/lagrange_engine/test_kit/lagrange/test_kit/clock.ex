if Mix.env() == :test do
  defmodule Lagrange.Test.Clock do
    @moduledoc """
    The clock a test controls (`testing/FR-009`): freezes `Lagrange.Engine.Clock`
    for the calling process and the processes it starts, and moves it on.
    """
    @moduledoc tier: :internal

    alias Lagrange.Engine.Clock

    @doc false
    @spec freeze(DateTime.t()) :: :ok
    def freeze(at \\ DateTime.utc_now()), do: Clock.Fake.bind(at)

    @doc false
    @spec advance(non_neg_integer()) :: DateTime.t()
    defdelegate advance(ms), to: Clock.Fake

    @doc false
    @spec now() :: DateTime.t()
    defdelegate now(), to: Clock

    @doc false
    @spec monotonic_time(System.time_unit()) :: integer()
    defdelegate monotonic_time(unit), to: Clock
  end
end
