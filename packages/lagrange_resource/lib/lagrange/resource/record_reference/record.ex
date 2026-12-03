defmodule Lagrange.Resource.RecordReference.Record do
  @moduledoc "A reference by role to a record of a registered kind (`tenancy/FR-037`)."
  @moduledoc tier: :internal
  defstruct [:role, :id_type, :__spark_metadata__]
  @type t :: %__MODULE__{role: atom(), id_type: :uuid | :string}
end
