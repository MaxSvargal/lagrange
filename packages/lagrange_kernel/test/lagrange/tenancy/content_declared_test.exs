defmodule Lagrange.Tenancy.ContentDeclaredTest do
  @moduledoc """
  Every table that carries an organization key declares `tenant_content`, and
  every removed table has a `(key, id)` index (`tenancy/FR-016`).

  A resource added later with a `tenant_id` and no declaration fails here
  naming the resource, rather than surviving the organization's removal.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Tenancy.Content

  @keys [:tenant_id, :owner_ref, :tenant_ref]

  @tag scenario: "tenancy/FR-016/S1"
  @tag subject: "Lagrange.Tenancy.Content/resource-organization-key-declares-tenant"
  test "every resource with an organization key declares tenant_content" do
    undeclared =
      for resource <- resources(),
          Enum.any?(@keys, &Ash.Resource.Info.attribute(resource, &1)),
          Ash.Resource.Info.data_layer(resource) == AshPostgres.DataLayer,
          :error == tenant_content_key(resource),
          do: resource

    assert undeclared == [],
           "these resources carry an organization key and declare no `tenant_content`: " <>
             inspect(undeclared)

    nullable =
      for {resource, key} <- Content.resources(),
          attribute = Ash.Resource.Info.attribute(resource, key),
          is_nil(attribute) or
            (attribute.allow_nil? and
               Lagrange.Resource.Info.tenant_content_unowned_rows(resource) == :error),
          do: {resource, key}

    assert nullable == [],
           "these declared keys are not a non-null attribute of their own resource, and no " <>
             "`unowned_rows` explains the nulls: #{inspect(nullable)}"
  end

  @tag scenario: "tenancy/FR-016/S5"
  @tag subject: "Lagrange.Tenancy.Content/removed-table-key-id-index"
  test "every removed table has a (key, id) index" do
    missing =
      for {resource, key, _children} <- Lagrange.Tenancy.Purge.steps(),
          not indexed?(AshPostgres.DataLayer.Info.table(resource), key),
          do: {resource, key}

    assert missing == [],
           "these removed tables have no index on (key, id), so a batch of the removal scans " <>
             "the table: #{inspect(missing)}"
  end

  @tag scenario: "tenancy/FR-016/S3"
  @tag subject: "Lagrange.Tenancy.Content/declared-resources-ones-removal-reads"
  test "the declared resources are the ones the removal reads" do
    assert Enum.sort(Content.resources()) ==
             Enum.sort(for r <- resources(), {:ok, k} <- [tenant_content_key(r)], do: {r, k})
  end

  @tag subject: "Lagrange.Tenancy.Content/declared-resource-removed-kept-or-product-offboarded"
  test "every declared table is removed, kept or offboarded by the product" do
    removed =
      for {resource, _key, children} <- Lagrange.Tenancy.Purge.steps(),
          member <- [resource | Enum.map(children, &elem(&1, 0))],
          do: AshPostgres.DataLayer.Info.table(member)

    accounted =
      MapSet.new(removed ++ Map.keys(Content.kept()) ++ Map.keys(Content.product_offboarded()))

    unaccounted =
      for {resource, _key} <- Content.resources(),
          AshPostgres.DataLayer.Info.table(resource) not in accounted,
          do: resource

    assert unaccounted == [],
           "these declared resources are neither removed, kept nor offboarded by the product: " <>
             inspect(unaccounted)
  end

  defp tenant_content_key(resource) do
    if Lagrange.Resource in Spark.extensions(resource),
      do: Lagrange.Resource.Info.tenant_content_key(resource),
      else: :error
  end

  defp resources do
    configured = Lagrange.Config.ash_domains(:lagrange_kernel)
    extra = Application.get_env(:lagrange_kernel, :tenant_content_domains, [])
    Enum.flat_map(configured ++ extra, &Ash.Domain.Info.resources/1)
  end

  defp indexed?(table, key) do
    %{rows: [[count]]} =
      Repo.query!(
        """
        SELECT count(*) FROM pg_index i
        JOIN pg_class c ON c.oid = i.indrelid
        JOIN pg_attribute k ON k.attrelid = c.oid AND k.attnum = i.indkey[0]
        JOIN pg_attribute s ON s.attrelid = c.oid AND s.attnum = i.indkey[1]
        WHERE c.relname = $1 AND c.relnamespace = 'public'::regnamespace
          AND k.attname = $2 AND s.attname = 'id' AND i.indpred IS NULL
        """,
        [table, Atom.to_string(key)]
      )

    count > 0
  end
end
