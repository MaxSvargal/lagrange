defmodule Lagrange.Tenancy.Content do
  @moduledoc """
  The organization's content as the resources declare it (`tenancy/FR-016`).

  Reads `tenant_content` from the resources of the configured Ash domains at
  run time, so Tenancy names no resource of another context. `order/1` puts
  each resource before the parents its foreign keys would block, from the
  `belongs_to` relationships and their references. A reference that cascades
  or nilifies adds no edge.
  """
  @moduledoc tier: :internal

  @type entry :: {module(), atom()}
  @type step :: {module(), atom(), [{module(), atom()}]}

  @doc "Every declared resource of the configured domains, as `{resource, key}`."
  @spec resources() :: [entry()]
  def resources do
    for resource <- all_resources(),
        {:ok, key} <- [Lagrange.Resource.Info.tenant_content_key(resource)],
        do: {resource, key}
  end

  @doc "Tables the removal keeps, with the reason their resource declared."
  @spec kept() :: %{String.t() => String.t()}
  def kept do
    for {resource, _key} <- resources(),
        {:ok, reason} <- [Lagrange.Resource.Info.tenant_content_kept(resource)],
        into: %{},
        do: {table(resource), reason}
  end

  @doc """
  Tables the product offboards itself (`offboarding :product`,
  `tenancy/FR-035`) among `entries`, with the reason their resource declared.
  The removal and the export leave them out.
  """
  @spec product_offboarded([entry()]) :: %{String.t() => String.t()}
  def product_offboarded(entries \\ resources()) do
    for {resource, _key} <- entries,
        {:ok, :product} <- [Lagrange.Resource.Info.tenant_content_offboarding(resource)],
        {:ok, reason} <- [Lagrange.Resource.Info.tenant_content_offboarding_reason(resource)],
        into: %{},
        do: {table(resource), reason}
  end

  @doc """
  The removal's steps, leaf-first: `{resource, key, children}`, where
  `children` lists `{child, source_attribute}` for each resource removed with
  that one, leaf-first among themselves.

  Raises when blocking references form a cycle, or when a `removed_with`
  parent is itself removed with another.
  """
  @spec order([entry()]) :: [step()]
  def order(entries) do
    offboarded = product_offboarded(entries)

    removed =
      for {resource, key} <- entries,
          not kept?(resource),
          not Map.has_key?(offboarded, table(resource)),
          do: {resource, key}

    keys = Map.new(removed)
    parents = Map.new(removed, fn {resource, _key} -> {resource, parent_link(resource, keys)} end)

    root = fn resource ->
      case parents[resource] do
        {parent, _attribute} -> parent
        nil -> resource
      end
    end

    edges =
      for {child, _key} <- removed,
          parent <- blocked_by(child, keys),
          root.(child) != root.(parent),
          uniq: true,
          do: {root.(child), root.(parent)}

    roots = for {resource, _key} <- removed, is_nil(parents[resource]), do: resource

    roots
    |> sort(edges)
    |> Enum.map(fn step ->
      members =
        for {resource, _key} <- removed, match?({^step, _}, parents[resource]), do: resource

      member_edges =
        for child <- members,
            parent <- blocked_by(child, keys),
            parent in members,
            do: {child, parent}

      children =
        members
        |> sort(member_edges)
        |> Enum.map(fn child -> {child, elem(parents[child], 1)} end)

      {step, keys[step], children}
    end)
  end

  defp parent_link(resource, keys) do
    with {:ok, name} <- Lagrange.Resource.Info.tenant_content_removed_with(resource) do
      relationship = Ash.Resource.Info.relationship(resource, name)
      parent = relationship.destination

      cond do
        not Map.has_key?(keys, parent) ->
          raise ArgumentError,
                "#{inspect(resource)} is removed with #{inspect(parent)}, which is not removed"

        match?({:ok, _}, Lagrange.Resource.Info.tenant_content_removed_with(parent)) ->
          raise ArgumentError,
                "#{inspect(resource)} is removed with #{inspect(parent)}, which is removed with another"

        true ->
          {parent, relationship.source_attribute}
      end
    else
      :error -> nil
    end
  end

  defp kept?(resource), do: match?({:ok, _}, Lagrange.Resource.Info.tenant_content_kept(resource))

  defp blocked_by(child, keys) do
    for relationship <- Ash.Resource.Info.relationships(child),
        relationship.type == :belongs_to,
        parent <- [removed_owner(relationship.destination, keys)],
        parent not in [nil, child],
        blocking?(child, relationship.name),
        do: parent
  end

  # A package names a stand-in for a host table it cannot reach; the purge
  # orders by the resource that owns that table.
  defp removed_owner(destination, keys) do
    cond do
      Map.has_key?(keys, destination) ->
        destination

      Ash.DataLayer.data_layer(destination) == AshPostgres.DataLayer ->
        Enum.find(Map.keys(keys), &(table(&1) == table(destination)))

      true ->
        nil
    end
  end

  defp blocking?(resource, relationship_name) do
    reference =
      Enum.find(
        AshPostgres.DataLayer.Info.references(resource),
        &(&1.relationship == relationship_name)
      )

    case reference do
      %{on_delete: on_delete} when on_delete in [:delete, :nilify] -> false
      _ -> true
    end
  end

  defp sort(nodes, edges), do: nodes |> Enum.sort_by(&table/1) |> take_ready(edges, [])

  defp take_ready([], _edges, done), do: Enum.reverse(done)

  defp take_ready(remaining, edges, done) do
    blocked? = fn node ->
      Enum.any?(edges, fn {from, to} -> to == node and from in remaining end)
    end

    case Enum.find(remaining, &(not blocked?.(&1))) do
      nil ->
        raise ArgumentError,
              "tenant content has a cycle of blocking references among " <>
                inspect(Enum.sort(remaining))

      node ->
        take_ready(List.delete(remaining, node), edges, [node | done])
    end
  end

  @doc "Every resource of the configured domains that carries `Lagrange.Resource`."
  @spec all_resources() :: [module()]
  def all_resources do
    domains =
      Lagrange.Config.ash_domains() ++
        Lagrange.Config.get_env(:lagrange_kernel, :tenant_content_domains, [])

    domains
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.filter(&(Lagrange.Resource in Spark.extensions(&1)))
  end

  defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)
end
