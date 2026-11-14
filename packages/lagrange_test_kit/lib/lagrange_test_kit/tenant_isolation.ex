defmodule LagrangeTestKit.TenantIsolation do
  @moduledoc """
  Proves every resource of a product's domains that declares
  `isolated?(true)` across two tenants (`testing/FR-296`), with row-level
  security on every tenant table for the run (`testing/FR-304`). For each
  read, update and destroy action, a row is seeded in tenant A through the
  resource's own create action with generated input; the action must reach
  that row run for tenant A with the policies binding the run's role, and
  must not reach it run for tenant B with the role exempt, so a leak in the
  action itself is found as it would leak with the switch off. A leak fails
  naming the resource and the action. A resource or action the helper cannot
  seed or exercise for its own tenant is printed as skipped, by name.

  The tenant tables are those carrying the product's tenant policy in each
  repo the domains' Postgres resources write through, and the table of each
  checked resource that carries any policy, as an opted-out product's own
  barrier (`platform/FR-248`). With any, call it from
  a test that is not `async`: the `ALTER TABLE`s roll back with the test and
  lock the tables until then. A product whose policy or setting is not
  `lagrange_tenant` and `lagrange.tenant` declares them once:

      config :lagrange_test_kit, LagrangeTestKit.TenantIsolation,
        policy: "tenant_isolation",
        setting: "app.tenant",
        owner_role: "app_owner"

      test "every isolated resource keeps to its tenant" do
        LagrangeTestKit.TenantIsolation.assert_isolated([MyApp.Catalog],
          skip: [{MyApp.Catalog.Feed, "its create fetches the feed"}]
        )
      end
  """
  @moduledoc tier: :public

  import ExUnit.Assertions, only: [flunk: 1]

  alias LagrangeTestKit.RowLevelSecurity

  @actions [:read, :update, :destroy]
  @tenant_tables "SELECT DISTINCT tablename FROM pg_policies " <>
                   "WHERE policyname = $1 OR tablename = ANY($2)"
  @defaults [policy: "lagrange_tenant", setting: "lagrange.tenant", owner_role: nil]

  @doc """
  Runs the proof over `domains` and returns `%{checked: [{resource, action}],
  skipped: [{resource, reason}]}`. Options: `tenants:` the two tenant ids
  (default two new UUIDs), `scope:` the action options for a tenant (default
  `&[tenant: &1, context: %{tenant_id: &1}]`), `skip:` `{resource, reason}`
  pairs, and `policy:`, `setting:` and `owner_role:` over the configured ones.
  """
  def assert_isolated(domains, opts \\ []) do
    %{policy: policy} = settings(opts)

    {a, b} =
      Keyword.get_lazy(opts, :tenants, fn -> {Ash.UUID.generate(), Ash.UUID.generate()} end)

    scope = Keyword.get(opts, :scope, &[tenant: &1, context: %{tenant_id: &1}])
    tenants = %{id: a, own: scope.(a), other: scope.(b)}

    resources =
      for domain <- domains,
          resource <- Ash.Domain.Info.resources(domain),
          isolated?(resource),
          uniq: true,
          do: resource

    {skipped, proofs} =
      resources
      |> Enum.flat_map(&plan(&1, Keyword.get(opts, :skip, [])))
      |> Enum.split_with(&match?({:skipped, _, _}, &1))

    tables = tenant_tables(resources, policy)
    own = under(tables, &RowLevelSecurity.enforced/3, proofs, tenants.own, tenants)
    other = under(tables, &RowLevelSecurity.bypassing/3, proofs, tenants.other, tenants)
    enforced = Map.keys(tables)
    results = skipped ++ Enum.map(proofs, &verdict(&1, own[&1], other[&1], enforced))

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

  defp plan(resource, skip) do
    create = Ash.Resource.Info.primary_action(resource, :create) || first(resource, :create)

    cond do
      reason = List.keyfind(skip, resource, 0) ->
        [{:skipped, resource, elem(reason, 1)}]

      is_nil(create) ->
        [{:skipped, resource, "no create action to seed a row with"}]

      true ->
        for action <- Ash.Resource.Info.actions(resource),
            action.type in @actions,
            do: plan(resource, create, action)
    end
  end

  defp plan(resource, create, action) do
    case generate(resource, action) do
      {:ok, input} -> {:proof, resource, create, action, input}
      {:error, reason} -> {:skipped, resource, reason}
    end
  end

  defp under(tables, mode, proofs, scope, tenants) do
    prove = fn -> Map.new(proofs, &{&1, reaches(&1, scope, tenants)}) end

    Enum.reduce(tables, prove, fn {repo, names}, inner ->
      fn -> mode.(repo, names, inner) end
    end).()
  end

  defp verdict({:proof, resource, _create, action, _input}, own, other, enforced) do
    case {own, other} do
      {_own, {:ok, true}} -> {:leak, resource, action.name, action.type}
      {{:ok, true}, {:ok, false}} -> {:checked, resource, action.name}
      {{:error, reason}, _other} -> {:skipped, resource, reason}
      {_own, {:error, reason}} -> {:skipped, resource, reason}
      {{:ok, false}, _other} -> {:skipped, resource, unreached(resource, action, enforced)}
    end
  end

  defp unreached(resource, action, enforced) do
    with_policies = if repo(resource) in enforced, do: " with row-level security on", else: ""
    "#{inspect(action.name)} does not reach its own tenant's row" <> with_policies
  end

  defp reaches({:proof, resource, create, action, input}, scope, tenants) do
    with {:ok, row} <- seed(resource, create, tenants) do
      {:ok, run(action, resource, row, input, scope)}
    end
  end

  @doc false
  @spec settings(keyword()) :: %{
          policy: String.t(),
          setting: String.t(),
          owner_role: String.t() | nil
        }
  def settings(opts \\ []) do
    configured = LagrangeTestKit.Config.get_env(:lagrange_test_kit, __MODULE__, [])

    @defaults
    |> Keyword.merge(configured)
    |> Keyword.merge(Keyword.take(opts, Keyword.keys(@defaults)))
    |> Map.new()
  end

  defp tenant_tables(resources, policy) do
    checked =
      resources
      |> Enum.map(&Spark.Dsl.Extension.get_opt(&1, [:postgres], :table, nil))
      |> Enum.reject(&is_nil/1)

    for repo <- resources |> Enum.map(&repo/1) |> Enum.reject(&is_nil/1) |> Enum.uniq(),
        %{rows: rows} = repo.query!(@tenant_tables, [policy, checked]),
        rows != [],
        into: %{},
        do: {repo, List.flatten(rows)}
  end

  defp repo(resource) do
    case Spark.Dsl.Extension.get_opt(resource, [:postgres], :repo, nil) do
      fun when is_function(fun, 2) -> fun.(resource, :mutate)
      repo -> repo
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
      {:error, reason} when is_binary(reason) ->
        {:error, reason}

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
