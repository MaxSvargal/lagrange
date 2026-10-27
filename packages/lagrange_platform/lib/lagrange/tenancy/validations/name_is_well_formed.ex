defmodule Lagrange.Tenancy.Validations.NameIsWellFormed do
  @moduledoc """
  Refuses to write a tenant name `Lagrange.Tenancy.TenantName` rejects. Declared
  on the resource so every action that writes `:name` inherits it.

  Checks only a name being changed (`changing_attribute?/2`), never the stored
  one, so lifecycle actions such as suspend stay available on a row whose name
  predates the rule. The migration
  `20260821150000_repair_malformed_tenant_names` repairs such rows.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Tenancy.TenantName

  @impl true
  def validate(changeset, _opts, _context) do
    if Ash.Changeset.changing_attribute?(changeset, :name) do
      check(Ash.Changeset.get_attribute(changeset, :name))
    else
      :ok
    end
  end

  # `allow_nil? false` on the attribute reports absence; one error, not two.
  defp check(nil), do: :ok

  defp check(name) do
    case TenantName.validate(name) do
      {:ok, _accepted} -> :ok
      {:error, reason} -> {:error, field: :name, message: TenantName.message(reason)}
    end
  end

  # No `atomic/3`: an atomic-only update should fail loudly, not skip this.
end
