defmodule Lagrange.ModelAccess.Credential.StoredInTenant do
  @moduledoc """
  The stored row of the credential an update names belongs to the scope's tenant.

  The policy's `tenant_ref == ^context(:tenant_id)` compares the row the caller hands
  over, in memory. A row that is not stored, or is stored under another tenant, passes
  or fails by what the caller built, so a missing row answered `:not_found` where another
  tenant's answered `:forbidden`, and the answer told the caller whether an id exists
  (`verification/FR-013`). This reads the persisted `tenant_ref` instead: a row that is
  absent or another tenant's is refused the same way.

  `authorize?: false` on the read, because this read is the authorization
  (`Lagrange.Scope.Checks.owner_of/3`).
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.ModelAccess.Credential
  alias Lagrange.Scope.Checks

  @impl true
  def describe(_opts), do: "the stored credential belongs to the scope's tenant"

  @impl true
  def match?(_actor, %{changeset: %Ash.Changeset{data: %{id: id}} = changeset}, _opts)
      when is_binary(id) do
    with {:ok, tenant_id} <- Checks.scope_tenant(changeset),
         owner when is_binary(owner) <- Checks.owner_of(Credential, id, :tenant_ref) do
      owner == tenant_id
    else
      _ -> false
    end
  end

  def match?(_actor, %{changeset: %Ash.Changeset{data: %{id: nil}}}, _opts), do: {:ok, :unknown}
  def match?(_actor, _context, _opts), do: false
end
