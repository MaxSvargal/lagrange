defmodule Lagrange.Tenancy.Purge do
  @moduledoc """
  Removes a finalized organization's content rows, leaf-first
  (`tenancy/FR-015`).

  The steps come from the resources' `tenant_content` declarations
  (`Lagrange.Tenancy.Content`, `tenancy/FR-016`); a table keyed by an
  organization is either a step, removed with a step's batch, or a key of
  `kept/0` with its reason. `Lagrange.Tenancy.ContentDeclaredTest`
  holds the derived steps to the schema.
  """
  @moduledoc tier: :internal
  import Ecto.Query, only: [from: 2]

  alias Lagrange.Tenancy.Content

  require Ash.Query

  @batch 500

  @unowned [{"sandbox_availability_backfill", "owner_ref"}]

  @doc "The purge steps, leaf-first: `{resource, key, [{child, source_attribute}]}`."
  @spec steps() :: [Content.step()]
  def steps do
    case :persistent_term.get({__MODULE__, :steps}, nil) do
      nil ->
        steps = Content.order(Content.resources())
        :persistent_term.put({__MODULE__, :steps}, steps)
        steps

      steps ->
        steps
    end
  end

  @doc "Tables no resource owns, purged by `{table, tenant column}`."
  def unowned, do: @unowned

  @doc "Tenant-keyed tables the purge keeps, with the reason."
  def kept, do: Content.kept()

  @doc """
  Deletes every row of the organization's content, in batches of #{@batch}.
  Returns the count removed per table.
  """
  @spec run(Ecto.UUID.t()) :: {:ok, %{String.t() => non_neg_integer()}}
  def run(tenant_id) do
    owned =
      steps()
      |> Enum.flat_map(&purge(&1, tenant_id))
      |> Enum.reduce(%{}, fn {table, count}, counts ->
        Map.update(counts, table, count, &(&1 + count))
      end)

    unowned =
      Map.new(@unowned, fn {table, column} ->
        {count, _} =
          Lagrange.Resource.system_repo().delete_all(
            from(r in table, where: field(r, ^String.to_existing_atom(column)) == ^tenant_id)
          )

        {table, count}
      end)

    {:ok, Map.merge(owned, unowned)}
  end

  defp purge({resource, key, children}, tenant_id) do
    selected =
      resource
      |> Ash.Query.filter(^Ash.Expr.ref(key) == ^tenant_id)
      |> Ash.Query.select([:id])
      |> Ash.Query.sort(id: :asc)
      |> Ash.Query.limit(@batch)

    counts = delete_batches(resource, children, selected, nil, %{})
    Enum.to_list(counts)
  end

  defp delete_batches(resource, children, selected, after_id, counts) do
    query = if after_id, do: Ash.Query.filter(selected, id > ^after_id), else: selected
    {:ok, ids_query} = Ash.Query.data_layer_query(query)

    case ids_query |> Lagrange.Resource.system_repo().all() |> Enum.map(& &1.id) do
      [] ->
        Map.put_new(counts, table(resource), 0)

      ids ->
        counts =
          Enum.reduce(children, counts, fn {child, attribute}, counts ->
            add(counts, table(child), delete_where(child, Ash.Expr.ref(attribute), ids))
          end)

        count = delete_where(resource, Ash.Expr.ref(:id), ids)

        delete_batches(
          resource,
          children,
          selected,
          List.last(ids),
          add(counts, table(resource), count)
        )
    end
  end

  defp delete_where(resource, ref, ids) do
    {:ok, delete} = resource |> Ash.Query.filter(^ref in ^ids) |> Ash.Query.data_layer_query()
    {count, _} = Lagrange.Resource.system_repo().delete_all(Ecto.Query.exclude(delete, :select))
    count
  end

  defp add(counts, table, count), do: Map.update(counts, table, count, &(&1 + count))

  defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)
end
