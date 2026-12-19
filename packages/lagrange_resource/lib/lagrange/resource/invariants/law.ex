defmodule Lagrange.Resource.Invariants.Law do
  @moduledoc """
  One declared action law (`testing/FR-1265`): `idempotent :action`, running
  the action twice leaves the row running it once leaves, or `inverse :undo,
  of: :do, measure: expr(...)`, running `:do` then `:undo` returns `measure`
  to its value before `:do`.
  """
  @moduledoc tier: :public

  defstruct [
    :kind,
    :action,
    :of,
    :measure,
    on: [],
    __identifier__: nil,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          kind: :idempotent | :inverse,
          action: atom(),
          of: atom() | nil,
          measure: term(),
          on: [module()]
        }

  @doc "The subject key: `<Resource>.<action>/idempotent` or `<Resource>.<undo>/inverse`."
  @spec subject(module(), t()) :: String.t()
  def subject(resource, %__MODULE__{kind: kind, action: action}),
    do: "#{inspect(resource)}.#{action}/#{kind}"
end
