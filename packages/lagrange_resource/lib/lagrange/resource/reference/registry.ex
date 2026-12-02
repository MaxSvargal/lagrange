defmodule Lagrange.Resource.Reference.Registry do
  @moduledoc """
  The kinds a product's references may name and the resource that answers
  each (`tenancy/FR-038`, `tenancy/FR-039`). A product implements it; the
  `record_reference` section and `Lagrange.Resource.Reference.resolve/3`
  name the module.
  """
  @moduledoc tier: :extension

  @doc "Every kind a reference may hold."
  @callback kinds() :: [String.t()]

  @doc "The Ash resource that answers `kind`, or `nil` for a kind it does not know."
  @callback resource(kind :: String.t()) :: module() | nil
end
