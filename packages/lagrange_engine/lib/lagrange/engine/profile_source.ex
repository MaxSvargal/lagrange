defmodule Lagrange.Engine.ProfileSource do
  @moduledoc """
  The product's part of the shipped profiles (`agents/FR-275`,
  `platform/FR-036`), declared as its pipeline's `profile module`
  (`agents/FR-392`). Every callback is optional: a method stage without one
  gets no turn bound and the default tools, and a subject a role declares no
  effort or turn bound.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Pipelines

  @doc "The turns a method stage may take, which is also the ceiling any layer may give it."
  @callback max_turns() :: pos_integer()

  @doc "The built-in tools a method stage runs with."
  @callback tools() :: [String.t()] | :default

  @doc "The `effort:` and `max_turns:` of a subject a role declares."
  @callback effort(subject :: String.t()) :: keyword()

  @optional_callbacks max_turns: 0, tools: 0, effort: 1
  @doc false
  @spec max_turns(module() | nil) :: pos_integer() | nil
  def max_turns(seam), do: Pipelines.call(seam, :max_turns, [], nil)

  @doc false
  @spec tools(module() | nil) :: [String.t()] | :default
  def tools(seam), do: Pipelines.call(seam, :tools, [], :default)

  @doc false
  @spec effort(module() | nil, String.t()) :: keyword()
  def effort(seam, subject), do: Pipelines.call(seam, :effort, [subject], [])
end
