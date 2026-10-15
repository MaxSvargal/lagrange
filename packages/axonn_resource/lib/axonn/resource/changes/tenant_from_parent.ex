defmodule Axonn.Resource.Changes.TenantFromParent do
  @moduledoc """
  Sets a child row's organization from its parent when the row is created
  (`tenancy/FR-016`).

  Added by `Axonn.Resource.Transformers.TenantFromParent` to every create
  action of a resource that declares `from` in `tenant_content`. The key is
  forced on the changeset, so a caller's input never decides it.
  """
  use Ash.Resource.Change

  require Ash.Query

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
         {:ok, parent} when not is_nil(parent) <- read_parent(relationship, parent_id, parent_key) do
      Ash.Changeset.force_change_attribute(changeset, opts[:key], Map.fetch!(parent, parent_key))
    else
      _absent -> changeset
    end
  end

  defp read_parent(relationship, parent_id, parent_key) do
    relationship.destination
    |> Ash.Query.filter(^Ash.Expr.ref(relationship.destination_attribute) == ^parent_id)
    |> Ash.Query.select([parent_key])
    |> Ash.read_one(authorize?: false)
  end
end
