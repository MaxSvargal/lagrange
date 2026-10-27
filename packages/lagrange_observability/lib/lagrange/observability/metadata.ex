defmodule Lagrange.Observability.Metadata do
  @moduledoc """
  The closed metadata set every derived event carries (`observability/FR-003`):
  identifiers and bounded values, never content.
  """
  @moduledoc tier: :internal

  @doc "Keeps the allowed keys with bounded values; anything else is dropped or redacted."
  @spec new(map() | keyword()) :: map()
  defdelegate new(metadata), to: Lagrange.Resource.Span, as: :metadata

  @doc "The allowed keys."
  @spec keys() :: [atom()]
  defdelegate keys, to: Lagrange.Resource.Span
end
