defmodule Lagrange.Resource.Invariants.Issue do
  @moduledoc """
  One broken row, as the product's sink receives it (`platform/FR-128`).
  `{invariant, key}` is the same for the same row on every report, so a sink
  keeps one open issue per pair. `action` and `actor` are nil where a
  reconciliation found the row (`platform/FR-219`).
  """
  @moduledoc tier: :public

  @enforce_keys [:invariant, :on, :key, :values, :tenant]
  defstruct [:invariant, :on, :key, :values, :tenant, :action, :actor]

  alias Lagrange.Resource.Invariants.Invariant

  @type t :: %__MODULE__{
          invariant: String.t(),
          on: module(),
          key: term(),
          values: %{optional(String.t()) => term()},
          tenant: term(),
          action: atom() | nil,
          actor: term()
        }

  @doc false
  @spec new(Invariant.t(), %{key: term(), values: map()}, term()) :: t()
  def new(invariant, row, tenant) do
    %__MODULE__{
      invariant: Invariant.subject(invariant),
      on: invariant.on,
      key: row.key,
      values: row.values,
      tenant: tenant
    }
  end
end
