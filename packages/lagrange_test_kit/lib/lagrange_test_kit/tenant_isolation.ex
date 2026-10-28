defmodule LagrangeTestKit.TenantIsolation do
  @moduledoc """
  Proves every resource of a product's domains that declares
  `isolated?(true)` across two tenants (`testing/FR-296`). For each read,
  update and destroy action, a row is seeded in tenant A through the
  resource's own create action with generated input; the action must reach
  that row run for tenant A, and must not run for tenant B. A leak fails
  naming the resource and the action. A resource or action the helper cannot
  seed or exercise for its own tenant is printed as skipped, by name.

      test "every isolated resource keeps to its tenant" do
        LagrangeTestKit.TenantIsolation.assert_isolated([MyApp.Catalog],
          skip: [{MyApp.Catalog.Feed, "its create fetches the feed"}]
        )
      end
  """

  import ExUnit.Assertions, only: [flunk: 1]

  @actions [:read, :update, :destroy]

  @doc """
  Runs the proof over `domains` and returns `%{checked: [{resource, action}],
  skipped: [{resource, reason}]}`. Options: `tenants:` the two tenant ids
  (default two new UUIDs), `scope:` the action options for a tenant (default
  `&[tenant: &1, context: %{tenant_id: &1}]`), `skip:` `{resource, reason}`
  pairs.
  """
  def assert_isolated(domains, opts \\ []) do
    {a, b} =
      Keyword.get_lazy(opts, :tenants, fn -> {Ash.UUID.generate(), Ash.UUID.generate()} end)

    scope = Keyword.get(opts, :scope, &[tenant: &1, context: %{tenant_id: &1}])
    tenants = %{id: a, own: scope.(a), other: scope.(b)}

    results =
      for domain <- domains,
          resource <- Ash.Domain.Info.resources(domain),
          isolated?(resource),
          result <- prove(resource, Keyword.get(opts, :skip, []), tenants),
          uniq: true,
          do: result

    skipped = for {:skipped, resource, reason} <- results, do: {resource, reason}

    for {resource, reason} <- skipped,
        do: IO.puts("tenant isolation: skipped #{inspect(resource)}: #{reason}")

    case for(
           {:leak, resource, action, type} <- results,
           do: "#{inspect(resource)} #{inspect(action)} (#{type})"
         ) do
      [] ->
        %{
          checked: for({:checked, resource, action} <- results, do: {resource, action}),
          skipped: skipped
        }

      leaks ->
        flunk(
          "tenant isolation: these actions reach tenant A's row run for tenant B:\n  " <>
            Enum.join(leaks, "\n  ")
        )
    end
  end

  defp isolated?(resource),
    do: Spark.Dsl.Extension.get_opt(resource, [:tenant_isolation], :isolated?, nil) == true

  defp prove(resource, skip, tenants) do
    create = Ash.Resource.Info.primary_action(resource, :create) || first(resource, :create)

    cond do
      reason = List.keyfind(skip, resource, 0) ->
        [{:skipped, resource, elem(reason, 1)}]

      is_nil(create) ->
        [{:skipped, resource, "no create action to seed a row with"}]

      true ->
        for action <- Ash.Resource.Info.actions(resource),
            action.type in @actions,
            do: prove(resource, create, action, tenants)
    end
  end

  defp prove(resource, create, action, tenants) do
    with {:ok, input} <- generate(resource, action),
         {:ok, true} <- reaches(resource, create, action, input, tenants.own, tenants),
         {:ok, reached?} <- reaches(resource, create, action, input, tenants.other, tenants) do
      if reached?,
        do: {:leak, resource, action.name, action.type},
        else: {:checked, resource, action.name}
    else
      {:ok, false} ->
        {:skipped, resource, "#{inspect(action.name)} does not reach its own tenant's row"}

      {:error, reason} ->
        {:skipped, resource, reason}
    end
  end

  defp reaches(resource, create, action, input, scope, tenants) do
    with {:ok, row} <- seed(resource, create, tenants) do
      {:ok, run(action, resource, row, input, scope)}
    end
  end

  defp seed(resource, create, tenants) do
    attribute = Ash.Resource.Info.multitenancy_attribute(resource) || :tenant_id

    with {:ok, input} <- generate(resource, create),
         {:ok, row} <-
           resource
           |> Ash.Changeset.for_create(create.name, input, tenants.own ++ [authorize?: false])
           |> Ash.Changeset.force_change_attribute(attribute, tenants.id)
           |> Ash.create(authorize?: false) do
      {:ok, row}
    else
      {:error, error} ->
        {:error, "could not seed a row through #{inspect(create.name)}: #{message(error)}"}
    end
  end

  defp run(%{type: :read, name: name}, resource, row, input, scope) do
    keys = Ash.Resource.Info.primary_key(resource)

    case resource |> Ash.Query.for_read(name, input, scope) |> Ash.read() do
      {:ok, found} -> Enum.any?(rows(found), &(Map.take(&1, keys) == Map.take(row, keys)))
      {:error, _} -> false
    end
  end

  defp run(%{type: :update, name: name}, _resource, row, input, scope),
    do: match?({:ok, _}, row |> Ash.Changeset.for_update(name, input, scope) |> Ash.update())

  defp run(%{type: :destroy, name: name}, _resource, row, input, scope),
    do: row |> Ash.Changeset.for_destroy(name, input, scope) |> Ash.destroy() |> destroyed?()

  defp destroyed?(:ok), do: true
  defp destroyed?({:ok, _}), do: true
  defp destroyed?(_), do: false

  defp rows(%{results: results}), do: results
  defp rows(results) when is_list(results), do: results
  defp rows(nil), do: []
  defp rows(row), do: [row]

  defp generate(resource, action) do
    {:ok, resource |> Ash.Generator.action_input(action.name) |> Enum.at(0)}
  rescue
    error -> {:error, "cannot generate input for #{inspect(action.name)}: #{message(error)}"}
  end

  defp first(resource, type),
    do: Enum.find(Ash.Resource.Info.actions(resource), &(&1.type == type))

  defp message(error),
    do: error |> Exception.message() |> String.split("\n", trim: true) |> List.first()
end
