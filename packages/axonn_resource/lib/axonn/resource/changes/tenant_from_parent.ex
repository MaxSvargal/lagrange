defmodule Axonn.Resource.Changes.TenantFromParent do
  @moduledoc """
  Sets a child row's organization from its parent when the row is created
  (`tenancy/FR-016`).

  Added by `Axonn.Resource.Transformers.TenantFromParent` to every create
  action of a resource that declares `from` in `tenant_content`. The key is
  forced on the changeset, so a caller's input never decides it. A parent
  in another organization than the action's is refused.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def init(opts) do
    if is_atom(opts[:relationship]) and is_atom(opts[:key]),
      do: {:ok, opts},
      else: {:error, "TenantFromParent needs `:relationship` and `:key`"}
  end

  @impl true
  def change(changeset, opts, _context) do
    Ash.Changeset.before_action(changeset, &fill(&1, opts))
  end

  defp fill(changeset, opts) do
    relationship = Ash.Resource.Info.relationship(changeset.resource, opts[:relationship])
    parent_id = Ash.Changeset.get_attribute(changeset, relationship.source_attribute)

    with false <- is_nil(parent_id),
         {:ok, parent_key} <- Axonn.Resource.Info.tenant_content_key(relationship.destination),
         parent when not is_nil(parent) <-
           Axonn.Scope.Checks.parent(changeset, relationship.destination, parent_id) do
      key = Map.fetch!(parent, parent_key)

      case Axonn.Scope.Checks.scope_tenant(changeset) do
        {:ok, tenant_id} when tenant_id != key ->
          Ash.Changeset.add_error(changeset,
            field: relationship.source_attribute,
            message: "belongs to another organization"
          )

        _same_or_unscoped ->
          Ash.Changeset.force_change_attribute(changeset, opts[:key], key)
      end
    else
      _absent -> changeset
    end
  end
end
