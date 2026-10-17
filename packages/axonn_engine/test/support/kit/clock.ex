defmodule Axonn.Test.Clock do
  @moduledoc """
  The clock a test controls (`testing/FR-009`): freezes `Axonn.Engine.Clock`
  for the calling process and the processes it starts, and moves it on.
  """

  alias Axonn.Engine.Clock

  @doc "Freezes the clock at `at` for this test."
  @spec freeze(DateTime.t()) :: :ok
  def freeze(at \\ DateTime.utc_now()), do: Clock.Fake.bind(at)

  @doc "Moves the frozen clock `ms` milliseconds on and answers the new now."
  @spec advance(non_neg_integer()) :: DateTime.t()
  defdelegate advance(ms), to: Clock.Fake

  @doc "Now, as the engine reads it."
  @spec now() :: DateTime.t()
  defdelegate now(), to: Clock

  @doc "The monotonic time in `unit`, as the engine reads it."
  @spec monotonic_time(System.time_unit()) :: integer()
  defdelegate monotonic_time(unit), to: Clock
end
