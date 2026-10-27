defmodule Lagrange.Engine.Pipeline.Dsl.Gate.Action do
  @moduledoc """
  A way to answer a gate and where it sends the run (`agents/FR-453`): an
  effect is `:resume`, `{:reruns, role}`, `{:skip_to, stage}` or `:cancel`.
  """
  @moduledoc tier: :internal
  defstruct [
    :name,
    :label,
    :__spark_metadata__,
    style: :secondary,
    inputs: :all,
    effect: :resume
  ]

  @type t :: %__MODULE__{}
end
