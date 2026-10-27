defmodule Lagrange.Assets.Checks.OwnsBothSides do
  @moduledoc """
  The scope's tenant owns **both** the asset and the tag an attachment names.

  ## Checking one side is the hole

  Another tenant's tag on this tenant's asset publishes that tenant's vocabulary
  here; this tenant's tag on another tenant's asset writes into a row the actor
  may not touch. Both directions are refused, whichever side the actor owns.

  Three values must agree, not two: the `tenant_id` on the changeset, the
  asset's persisted owner, and the tag's. `Lagrange.Scope.Checks.agrees?/3` is the
  two-value form and is applied twice here rather than loosened.

  ⚠️ The claimed-value half is defence in depth: `:attach` declares `multitenancy
  :enforce`, so Ash overwrites the accepted `tenant_id` before any check runs.

  The comparison still holds if that setting is ever relaxed.

  ⚠️ This check is why the join is a resource: a `many_to_many` through an
  unmanaged table has nowhere to hang it.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Assets.Asset
  alias Lagrange.Assets.Tag
  alias Lagrange.Scope.Checks

  @impl true
  def describe(_opts), do: "the scope's tenant owns both the asset and the tag"

  @impl true
  def match?(_actor, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    with {:ok, tenant_id} <- Checks.scope_tenant(changeset),
         asset_id when is_binary(asset_id) <-
           Ash.Changeset.get_attribute(changeset, :asset_id),
         tag_id when is_binary(tag_id) <- Ash.Changeset.get_attribute(changeset, :tag_id) do
      claimed = Ash.Changeset.get_attribute(changeset, :tenant_id)

      Checks.agrees?(claimed, owner_of(Asset, asset_id, tenant_id), tenant_id) and
        Checks.agrees?(claimed, owner_of(Tag, tag_id, tenant_id), tenant_id)
    else
      _ -> false
    end
  end

  def match?(_actor, _context, _opts), do: false

  # `authorize?: false` because this read *is* the authorization; going through
  # policy here would ask the same question one level down forever.
  #
  # ⚠️ Scoped to the scope's tenant: an unscoped `Ash.get/3` on these
  # attribute-multitenant resources refuses, which would refuse every attachment.
  # Scoped, not-found and not-yours are the same answer, which is what this wants.
  defp owner_of(resource, id, tenant_id) do
    case Ash.get(resource, id, authorize?: false, tenant: tenant_id) do
      {:ok, %{tenant_id: owner}} -> owner
      _ -> nil
    end
  end
end
