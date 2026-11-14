defmodule Lagrange.Resource.Validations.ReadOnlyScope do
  @moduledoc """
  Refuses a create, update or destroy run under a read-only
  `Lagrange.Scope` (`platform/FR-246`). Added to every resource by
  `Lagrange.Resource.Transformers.ReadOnlyScope`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, _opts, _context), do: refuse(changeset.context)

  @impl true
  def atomic(changeset, _opts, _context), do: refuse(changeset.context)

  defp refuse(%{access: :read} = context),
    do:
      {:error,
       Lagrange.Scope.ReadOnly.exception(
         tenant_id: context[:tenant_id],
         state: context[:tenant_state]
       )}

  defp refuse(_context), do: :ok
end
