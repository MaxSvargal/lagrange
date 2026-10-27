defmodule Lagrange.Engine.Pipeline.Dsl.Route do
  @moduledoc "A declared route and the step a run on it starts at (`agents/FR-282`, `agents/FR-394`)."
  @moduledoc tier: :internal
  defstruct [:name, :start, :parked, :__spark_metadata__, shared?: false]

  @type t :: %__MODULE__{}
end
