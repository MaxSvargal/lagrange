defmodule Lagrange.Engine.Flow.Dsl.Compensates do
  @moduledoc "A step whose compensation leaves the state before the step (`verification/FR-1244`)."
  @moduledoc tier: :internal
  defstruct [:step, :input, :over, :__spark_metadata__]

  @type t :: %__MODULE__{}
end
