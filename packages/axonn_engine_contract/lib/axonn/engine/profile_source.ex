defmodule Axonn.Engine.ProfileSource do
  @moduledoc """
  The product's part of the shipped profiles (`agents/FR-275`), declared as
  its pipeline's `profile module` (`agents/FR-392`). Every callback is
  optional: a lane without one gets no turn bound and the default tools, and
  a capture subject no effort or turn bound.
  """

  @doc "The turns a lane may take, which is also the ceiling any layer may give it."
  @callback max_turns() :: pos_integer()

  @doc "The built-in tools a lane runs with."
  @callback tools() :: [String.t()] | :default

  @doc "The `effort:` and `max_turns:` of a capture subject."
  @callback capture(subject :: String.t()) :: keyword()

  @optional_callbacks max_turns: 0, tools: 0, capture: 1
end
