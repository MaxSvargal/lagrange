defmodule Lagrange.AshOpts do
  @moduledoc """
  Narrows a caller's keyword options to the ones an Ash call reads for
  authorization: `:scope`, `:actor` and `:authorize?`.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]

  @keys [:scope, :actor, :authorize?]

  @doc "Keeps only the `:scope`, `:actor` and `:authorize?` entries of `opts`."
  @spec take(keyword()) :: keyword()
  def take(opts), do: Keyword.take(opts, @keys)

  @doc """
  Like `take/1`, but falls back to `[authorize?: false]` when none is given:
  a run of a tenant that is not `active` is released without a scope, which
  `Lagrange.Scope.for_tenant/2` would refuse.
  """
  @spec take_or_unauthorized(keyword()) :: keyword()
  def take_or_unauthorized(opts) do
    case take(opts) do
      [] -> [authorize?: false]
      taken -> taken
    end
  end
end
