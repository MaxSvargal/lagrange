defmodule Axonn.Resource.Changes.ReadParent do
  @moduledoc """
  Reads a create's parent row once and keeps it on the changeset's context
  under `:axonn_parent`, as `%{{parent_resource, parent_id} => row_or_nil}`
  (`tenancy/FR-017`).

  Added by `Axonn.Resource.Transformers.TenantFromParent` at the head of
  every create action of a resource that declares `from` in
  `tenant_content`. `Axonn.Scope.Checks.parent/3` is how a check reads it.

  ⚠️ Load-bearing: it always replaces whatever `:axonn_parent` the caller's
  context held, and removes it when the foreign key is unset, so a caller
  cannot name a parent's owner.
  """
  use Ash.Resource.Change

  require Ash.Query

  @impl true
  def init(opts) do
    if is_atom(opts[:relationship]),
      do: {:ok, opts},
      else: {:error, "ReadParent needs `:relationship`"}
  end

  @doc """
  Keeps `row` as `resource`'s row `id` on a changeset already built, for
  server code that sets a create's foreign key after the build and holds
  the parent already. Replaces any parent kept before.
  """
  @spec keep(Ash.Changeset.t(), Ash.Resource.t(), term(), Ash.Resource.Record.t() | nil) ::
          Ash.Changeset.t()
  def keep(changeset, resource, id, row) do
    %{changeset | context: Map.put(changeset.context, :axonn_parent, %{{resource, id} => row})}
  end

  @impl true
  def change(changeset, opts, _context) do
    relationship = Ash.Resource.Info.relationship(changeset.resource, opts[:relationship])
    parent_id = Ash.Changeset.get_attribute(changeset, relationship.source_attribute)

    case read(relationship, parent_id) do
      {:ok, row} -> keep(changeset, relationship.destination, parent_id, row)
      :none -> %{changeset | context: Map.delete(changeset.context, :axonn_parent)}
    end
  end

  defp read(_relationship, nil), do: :none

  defp read(relationship, parent_id) do
    relationship.destination
    |> Ash.Query.filter(^Ash.Expr.ref(relationship.destination_attribute) == ^parent_id)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, row} -> {:ok, row}
      {:error, _error} -> :none
    end
  end
end
