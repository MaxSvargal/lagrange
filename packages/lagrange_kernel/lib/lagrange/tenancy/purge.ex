defmodule Lagrange.Tenancy.Purge do
  @moduledoc """
  Removes a finalized organization's content rows, leaf-first
  (`tenancy/FR-015`).

  The steps come from the resources' `tenant_content` declarations
  (`Lagrange.Tenancy.Content`, `tenancy/FR-016`); a table keyed by an
  organization is either a step, removed with a step's batch, a key of
  `kept/0` with its reason, or offboarded by the product
  (`Content.product_offboarded/1`, `tenancy/FR-035`). `Lagrange.Tenancy.ContentDeclaredTest`
  holds the derived steps to the schema.
  """
  @moduledoc tier: :internal
  import Ecto.Query, only: [from: 2]

  alias Lagrange.Tenancy.Content

  require Ash.Expr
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

  @doc """
  Deletes one step's rows of the organization, paging by the resource's
  primary key, and returns the count removed per table.
  """
  @spec purge(Content.step(), Ecto.UUID.t()) :: [{String.t(), non_neg_integer()}]
  def purge({resource, key, children}, tenant_id) do
    primary_key = Ash.Resource.Info.primary_key(resource)
    links = Enum.map(children, fn {child, attribute} -> {child, attribute, parent_key(child)} end)

    selected =
      resource
      |> Ash.Query.filter(^Ash.Expr.ref(key) == ^tenant_id)
      |> Ash.Query.select(Enum.uniq(primary_key ++ Enum.map(links, &elem(&1, 2))))
      |> Ash.Query.sort(Enum.map(primary_key, &{&1, :asc}))
      |> Ash.Query.limit(@batch)

    resource |> delete_batches(primary_key, links, selected, nil, %{}) |> Enum.to_list()
  end

  @doc "The filter of the rows after `row` in `primary_key` order."
  @spec after_row([atom()], map()) :: term()
  def after_row(primary_key, row) do
    primary_key
    |> Enum.with_index()
    |> Enum.map(fn {name, index} ->
      primary_key
      |> Enum.take(index)
      |> Enum.reduce(
        Ash.Expr.expr(^Ash.Expr.ref(name) > ^Map.fetch!(row, name)),
        &Ash.Expr.expr(^Ash.Expr.ref(&1) == ^Map.fetch!(row, &1) and ^&2)
      )
    end)
    |> Enum.reduce(&Ash.Expr.expr(^&2 or ^&1))
  end

  defp parent_key(child) do
    {:ok, name} = Lagrange.Resource.Info.tenant_content_removed_with(child)
    Ash.Resource.Info.relationship(child, name).destination_attribute
  end

  defp delete_batches(resource, primary_key, links, selected, last, counts) do
    query = if last, do: Ash.Query.filter(selected, ^after_row(primary_key, last)), else: selected
    {:ok, rows_query} = Ash.Query.data_layer_query(query)

    case Lagrange.Resource.system_repo().all(rows_query) do
      [] ->
        Map.put_new(counts, table(resource), 0)

      rows ->
        counts =
          Enum.reduce(links, counts, fn {child, attribute, parent_key}, counts ->
            values = Enum.map(rows, &Map.fetch!(&1, parent_key))

            add(
              counts,
              table(child),
              delete_where(child, Ash.Expr.expr(^Ash.Expr.ref(attribute) in ^values))
            )
          end)

        count = delete_where(resource, matching(primary_key, rows))

        delete_batches(
          resource,
          primary_key,
          links,
          selected,
          List.last(rows),
          add(counts, table(resource), count)
        )
    end
  end

  defp matching([name], rows),
    do: Ash.Expr.expr(^Ash.Expr.ref(name) in ^Enum.map(rows, &Map.fetch!(&1, name)))

  defp matching(primary_key, rows) do
    rows
    |> Enum.map(fn row ->
      primary_key
      |> Enum.map(&Ash.Expr.expr(^Ash.Expr.ref(&1) == ^Map.fetch!(row, &1)))
      |> Enum.reduce(&Ash.Expr.expr(^&2 and ^&1))
    end)
    |> Enum.reduce(&Ash.Expr.expr(^&2 or ^&1))
  end

  defp delete_where(resource, filter) do
    {:ok, delete} = resource |> Ash.Query.filter(^filter) |> Ash.Query.data_layer_query()
    {count, _} = Lagrange.Resource.system_repo().delete_all(Ecto.Query.exclude(delete, :select))
    count
  end

  defp add(counts, table, count), do: Map.update(counts, table, count, &(&1 + count))

  defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)
end
