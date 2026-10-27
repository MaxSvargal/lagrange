defmodule Lagrange.Metering.Changes.DeidentifyLateWrite do
  @moduledoc """
  Stores a metering write for an offboarded tenant under the tenant's
  surrogate (`metering/FR-031`).

  A unit queued before `finalize_offboarding` can be written after it, and
  would otherwise put the tenant's own id back into a retained row. The write
  is kept, not refused: the consumption happened and its record stays
  resolvable, only the identifier changes.

  A write whose surrogate cannot be computed (no key configured) is left
  as it is: no tenant can have been offboarded without the key.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Metering.Changes.DeidentifyTenantRecords
  alias Lagrange.Metering.OffboardedTenant

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, &rewrite/1)
  end

  defp rewrite(changeset) do
    case Ash.Changeset.get_attribute(changeset, :tenant_ref) do
      tenant_ref when is_binary(tenant_ref) -> rewrite(changeset, surrogate(tenant_ref))
      _none -> changeset
    end
  end

  defp rewrite(changeset, nil), do: changeset

  defp rewrite(changeset, surrogate) do
    if OffboardedTenant.marked?(surrogate) do
      changeset
      |> Ash.Changeset.force_change_attribute(:tenant_ref, surrogate)
      |> flag_deidentified()
    else
      changeset
    end
  end

  defp flag_deidentified(changeset) do
    if Ash.Resource.Info.attribute(changeset.resource, :tenant_deidentified) do
      Ash.Changeset.force_change_attribute(changeset, :tenant_deidentified, true)
    else
      changeset
    end
  end

  defp surrogate(tenant_ref) do
    DeidentifyTenantRecords.surrogate_for(tenant_ref)
  rescue
    RuntimeError -> nil
  end
end
