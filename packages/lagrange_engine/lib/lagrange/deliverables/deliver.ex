defmodule Lagrange.Deliverables.Deliver do
  @moduledoc "A declared deliverable: an artifact type and its file name pattern (`agents/FR-489`)."
  @moduledoc tier: :internal
  defstruct [:type, :name, :__identifier__, :__spark_metadata__]
  @type t :: %__MODULE__{type: atom(), name: String.t()}
end
