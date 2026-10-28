defmodule Lagrange.Deliverables.Flow do
  @moduledoc "A flow's declared deliverables (`agents/FR-489`)."
  @moduledoc tier: :internal
  defstruct [:name, :__identifier__, :__spark_metadata__, delivers: []]
  @type t :: %__MODULE__{name: atom(), delivers: [Lagrange.Deliverables.Deliver.t()]}
end
