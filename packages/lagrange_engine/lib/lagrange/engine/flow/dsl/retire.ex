defmodule Lagrange.Engine.Flow.Dsl.Retire do
  @moduledoc "A step a flow no longer has, and the step its runs resume at (`agents/FR-543`)."
  @moduledoc tier: :internal
  defstruct [:name, :resume_at, :__spark_metadata__]

  @type t :: %__MODULE__{}
end
