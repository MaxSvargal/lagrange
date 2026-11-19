defmodule Lagrange.Resource.Secrets.Declared do
  @moduledoc "One `secret` declaration (`platform/FR-283`)."
  @moduledoc tier: :internal
  defstruct [:name, __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom()}
end
