defmodule Lagrange.Resource.Changes.ReadParent do
  @moduledoc """
  Reads a create's parent row once and keeps it on the changeset's context
  under `:lagrange_parent`, as `%{{parent_resource, parent_id} => row_or_nil}`
  (`tenancy/FR-017`).

  Added by `Lagrange.Resource.Transformers.TenantFromParent` at the head of
  every create action of a resource that declares `from` in
  `tenant_content`. `Lagrange.Scope.Checks.parent/3` is how a check reads it.

  ⚠️ Load-bearing: it always replaces whatever `:lagrange_parent` the caller's
  context held, and removes it when the foreign key is unset, so a caller
  cannot name a parent's owner.

  ⚠️ The row is not whole: it carries the primary key, the keys its children
  hang off and are owned through, and `@kept`, the fields the checks reading it
  ask for. A check reading another parent field adds it there.
  """
  use Ash.Resource.Change

  require Ash.Query

  # `:origin`, `:current_stage` and `:failed_stage`: a run event names its
  # flow run's step from them (`engine/FR-563`), and its subject from
  # `:subject_resource` and `:subject_id` (`engine/FR-557`).
  @kept [
    :tenant_id,
    :owner_ref,
    :state,
    :origin,
    :current_stage,
    :failed_stage,
    :subject_resource,
    :subject_id
  ]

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
    %{changeset | context: Map.put(changeset.context, :lagrange_parent, %{{resource, id} => row})}
  end

  @impl true
  def change(changeset, opts, _context) do
    relationship = Ash.Resource.Info.relationship(changeset.resource, opts[:relationship])
    parent_id = parent_id(changeset, relationship)

    put(changeset, relationship, parent_id, read(relationship, List.wrap(parent_id)))
  end

  @impl true
  def batch_change([], _opts, _context), do: []

  def batch_change([first | _] = changesets, opts, _context) do
    relationship = Ash.Resource.Info.relationship(first.resource, opts[:relationship])
    parent_ids = Enum.map(changesets, &parent_id(&1, relationship))
    rows = read(relationship, parent_ids |> Enum.reject(&is_nil/1) |> Enum.uniq())

    Enum.zip_with(changesets, parent_ids, &put(&1, relationship, &2, rows))
  end

  defp parent_id(changeset, relationship),
    do: Ash.Changeset.get_attribute(changeset, relationship.source_attribute)

  defp put(changeset, relationship, parent_id, {:ok, rows}) when not is_nil(parent_id),
    do: keep(changeset, relationship.destination, parent_id, Map.get(rows, parent_id))

  defp put(changeset, _relationship, _parent_id, _unread),
    do: %{changeset | context: Map.delete(changeset.context, :lagrange_parent)}

  defp read(_relationship, []), do: {:ok, %{}}

  defp read(%{destination: resource, destination_attribute: attribute} = relationship, ids) do
    resource
    |> Ash.Query.filter(^Ash.Expr.ref(attribute) in ^ids)
    |> Ash.Query.select(fields(relationship))
    |> Ash.read(authorize?: false)
    |> case do
      {:ok, rows} -> {:ok, Map.new(rows, &{Map.fetch!(&1, attribute), &1})}
      {:error, _error} -> :error
    end
  end

  defp fields(%{destination: resource, destination_attribute: attribute}) do
    key =
      case Lagrange.Resource.Info.tenant_content_key(resource) do
        {:ok, key} -> [key]
        _none -> []
      end

    (Ash.Resource.Info.primary_key(resource) ++ [attribute | key] ++ @kept)
    |> Enum.uniq()
    |> Enum.filter(&Ash.Resource.Info.attribute(resource, &1))
  end
end
