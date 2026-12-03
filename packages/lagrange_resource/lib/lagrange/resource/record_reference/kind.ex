defmodule Lagrange.Resource.RecordReference.Kind do
  @moduledoc "A reference by role to a registered kind alone (`tenancy/FR-037`)."
  @moduledoc tier: :internal
  defstruct [:role, :__spark_metadata__]
  @type t :: %__MODULE__{role: atom()}
end
