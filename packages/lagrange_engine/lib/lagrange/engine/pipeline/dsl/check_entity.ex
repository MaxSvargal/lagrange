defmodule Lagrange.Engine.Pipeline.Dsl.CheckEntity do
  @moduledoc "A declared check: what it judges, who judges it and what its failure does."
  @moduledoc tier: :internal
  defstruct [
    :name,
    :judges,
    :implementation,
    :send_back,
    :hold_at,
    :refuses_on,
    :__spark_metadata__,
    blocking: true,
    records: []
  ]

  @type t :: %__MODULE__{}
end
