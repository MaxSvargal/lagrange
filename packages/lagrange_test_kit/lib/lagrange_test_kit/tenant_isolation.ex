defmodule LagrangeTestKit.TenantIsolation do
  @moduledoc """
  Proves every resource of a product's domains that declares Ash
  multitenancy or `isolated?(true)` across two tenants (`testing/FR-296`),
  with row-level security on every tenant table for the run
  (`testing/FR-304`). For each
  read, update and destroy action, a row is seeded in tenant A through the
  resource's own create action with generated input; the action must reach
  that row run for tenant A with the policies binding the run's role, and
  must not reach it run for tenant B with the role exempt, so a leak in the
  action itself is found as it would leak with the switch off. A leak fails
  naming the resource and the action. A read's argument named after an
  attribute takes the seeded row's value in both runs. A read that does not
  return its own tenant's row run for that tenant fails, unless `skip:` names
  its resource. A resource the helper cannot seed, a read forbidden to the
  run's actor or given invalid input, or an update or destroy it cannot
  exercise for its own tenant, is printed as skipped, by name; a run that
  checked no action fails.
  """
  @moduledoc tier: :public

  import ExUnit.Assertions, only: [flunk: 1]

  alias LagrangeTestKit.RowLevelSecurity

  @platform [authorize?: false]
  @actions [:read, :update, :destroy]
  @tenant_tables "SELECT DISTINCT tablename FROM pg_policies " <>
                   "WHERE policyname = $1 OR tablename = ANY($2)"
  @table_modes """
  SELECT c.relname,
         CASE
           WHEN pg_has_role(current_user, c.relowner, 'USAGE') THEN 'owned'
           WHEN CASE
                  WHEN EXISTS (SELECT 1 FROM pg_roles WHERE rolname = $2::name)
                  THEN pg_has_role(current_user, $2::name, 'MEMBER')
                       AND pg_has_role($2::name, c.relowner, 'USAGE')
                END THEN 'owner_role'
           WHEN c.relrowsecurity AND c.relforcerowsecurity THEN 'forced'
           ELSE 'refused'
         END,
         (SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user)
  FROM pg_class c
  WHERE c.relname = ANY($1::name[]) AND c.relkind IN ('r', 'p') AND pg_table_is_visible(c.oid)
  """
  @defaults [policy: "lagrange_tenant", setting: "lagrange.tenant", owner_role: nil]

  @doc """
  Runs the proof over `domains` and returns `%{checked: [{resource, action}],
  skipped: [{resource, reason}]}`. Options: `tenants:` the two tenant ids
  (default two new UUIDs), `scope:` the action options for a tenant (default
  `&[tenant: &1, context: %{tenant_id: &1}]`), `skip:` `{resource, reason}`
  pairs, `resources:` the resources to prove instead of the domains',
  and `policy:`, `setting:` and `owner_role:` over the configured ones.

  `inputs:` maps `{resource, action}` pairs to field overrides for
  `Ash.Generator.action_input/3`. Use fixed inputs to pair a seed's deadline
  with a read's cutoff. Unspecified fields are still generated. The proof
  supplies the tenant and takes matching read arguments from the seeded row.

  A read that does not return its own tenant's row run for that tenant
  fails the run after the leak check, naming the resource and the read
  (`testing/FR-296/S6`): pass `scope:` with an actor the read's policy
  admits, or name the resource in `skip:` with a reason.

  The tenant tables are those carrying the product's tenant policy in each
  repo the domains' Postgres resources write through, and the table of each
  checked resource that carries any policy, as an opted-out product's own
  barrier (`platform/FR-248`). With any, call it from
  a test that is not `async`: the `ALTER TABLE`s roll back with the test and
  lock the tables until then. A tenant table the run's role does not own is
  altered as `owner_role:` when the run's role may take it; otherwise it must
  already have row-level security enabled and forced, and is left as it is.
  `owner_role:` is the owner of the kit's `roles:` unless it names another.
  A product whose policy or setting is not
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
  def assert_isolated(domains, opts \\ []) do
    %{policy: policy, owner_role: owner_role} = settings(opts)

    {a, b} =
      Keyword.get_lazy(opts, :tenants, fn -> {Ash.UUID.generate(), Ash.UUID.generate()} end)

    scope = Keyword.get(opts, :scope, &[tenant: &1, context: %{tenant_id: &1}])
    inputs = Keyword.get(opts, :inputs, %{})
    tenants = %{id: a, own: scope.(a), other: scope.(b), inputs: inputs}

    resources = resources(domains, opts)

    {skipped, proofs} =
      resources
      |> Enum.flat_map(&plan(&1, Keyword.get(opts, :skip, []), inputs))
      |> Enum.split_with(&match?({:skipped, _, _}, &1))

    tables = resources |> tenant_tables(policy) |> Map.new(&modes(&1, owner_role))
    own = under(tables, :enforced, proofs, tenants.own, tenants)
    other = under(tables, :bypassing, proofs, tenants.other, tenants)
    enforced = Map.keys(tables)
    results = skipped ++ Enum.map(proofs, &verdict(&1, own[&1], other[&1], enforced))

    skipped = for {:skipped, resource, reason} <- results, do: {resource, reason}

    for {resource, reason} <- skipped,
        do: IO.puts("tenant isolation: skipped #{inspect(resource)}: #{reason}")

    checked = for {:checked, resource, action} <- results, do: {resource, action}

    hidden =
      for {:hidden, resource, action} <- results, do: "#{inspect(resource)} #{inspect(action)}"

    case for(
           {:leak, resource, action, type} <- results,
           do: "#{inspect(resource)} #{inspect(action)} (#{type})"
         ) do
      [] when hidden != [] ->
        flunk(
          "tenant isolation: these reads do not return their own tenant's row run for that tenant:\n  " <>
            Enum.join(hidden, "\n  ") <>
            "\nPass `scope:` with an actor the read's policy admits, " <>
            "or name the resource in `skip:` with a reason."
        )

      [] when checked == [] ->
        empty("tenant isolation: no action was checked", domains, skipped)

      [] ->
        %{checked: checked, skipped: skipped}

      leaks ->
        flunk(
          "tenant isolation: these actions reach tenant A's row run for tenant B:\n  " <>
            Enum.join(leaks, "\n  ")
        )
    end
  end

  @doc """
  Runs, with no tenant, every read the resources `assert_isolated/2` selects
  offer: each read action, and a count, an existence check and a get by
  primary key through the primary read (`testing/FR-1086`). Each must end in
  an error naming the missing tenant; any other outcome, an empty result
  included, fails naming the resource and the read. No row is seeded.

  Returns `%{checked: [{resource, read}], skipped: [{resource, reason}],
  global: [resource]}`, where a read through the primary read is
  `{:count, action}`, `{:exists?, action}` or `{:get, action}`, and a resource
  whose multitenancy is `global? true` is listed and not run. Options:
  `resources:` and `skip:`, as for `assert_isolated/2`.

      test "no resource is read without a tenant" do
        LagrangeTestKit.TenantIsolation.assert_tenant_required([MyApp.Catalog])
      end
  """
  def assert_tenant_required(domains, opts \\ []) do
    {global, resources} =
      domains |> resources(opts) |> Enum.split_with(&Ash.Resource.Info.multitenancy_global?/1)

    results = Enum.flat_map(resources, &tenantless(&1, Keyword.get(opts, :skip, [])))
    skipped = for {:skipped, resource, reason} <- results, do: {resource, reason}
    checked = for {:refused, resource, read} <- results, do: {resource, read}

    for resource <- global,
        do: IO.puts("tenant required: #{inspect(resource)} is global, readable without a tenant")

    for {resource, reason} <- skipped,
        do: IO.puts("tenant required: skipped #{inspect(resource)}: #{reason}")

    case for({:answered, resource, read, how} <- results, do: {resource, read, how}) do
      [] when checked == [] ->
        empty("tenant required: no read was checked", domains, skipped)

      [] ->
        %{checked: checked, skipped: skipped, global: global}

      answered ->
        flunk(
          "tenant required: these reads do not refuse a missing tenant:" <>
            Enum.map_join(answered, fn {resource, read, how} ->
              "\n  #{inspect(resource)} #{inspect(read)} #{how}"
            end)
        )
    end
  end

  defp tenantless(resource, skip) do
    case List.keyfind(skip, resource, 0) do
      {resource, reason} ->
        [{:skipped, resource, reason}]

      nil ->
        for({read, run} <- reads(resource), do: refusal(resource, read, run)) ++
          aggregates(resource)
    end
  end

  defp reads(resource) do
    for %{type: :read} = action <- Ash.Resource.Info.actions(resource) do
      {action.name,
       with {:ok, input} <- generate(resource, action) do
         {:ok,
          fn ->
            resource
            |> Ash.Query.for_read(action.name, input)
            |> Ash.read(@platform ++ page(action))
          end}
       end}
    end
  end

  defp page(%{pagination: %{required?: true, default_limit: nil}}), do: [page: [limit: 1]]
  defp page(_action), do: []

  defp aggregates(resource) do
    case Ash.Resource.Info.primary_action(resource, :read) do
      nil ->
        []

      %{name: name} = action ->
        runs =
          with {:ok, input} <- generate(resource, action) do
            query = fn -> Ash.Query.for_read(resource, name, input) end

            {:ok,
             [
               {{:count, name}, fn -> Ash.count(query.(), @platform) end},
               {{:exists?, name}, fn -> Ash.exists(query.(), @platform) end},
               {{:get, name}, fn -> Ash.get(resource, key(resource), @platform) end}
             ]}
          end

        case runs do
          {:ok, runs} -> for {read, run} <- runs, do: refusal(resource, read, {:ok, run})
          {:error, reason} -> [{:skipped, resource, reason}]
        end
    end
  end

  defp key(resource) do
    for name <- Ash.Resource.Info.primary_key(resource), into: %{} do
      %{type: type, constraints: constraints} = Ash.Resource.Info.attribute(resource, name)
      {name, type |> Ash.Type.generator(constraints) |> Enum.at(0)}
    end
  end

  defp refusal(resource, _read, {:error, reason}), do: {:skipped, resource, reason}

  defp refusal(resource, read, {:ok, run}) do
    case attempt(run) do
      {:error, error} ->
        if tenant_required?(error),
          do: {:refused, resource, read},
          else: {:answered, resource, read, "failed for another reason: #{message(error)}"}

      answer ->
        {:answered, resource, read,
         "answered without a tenant: #{inspect(answer, limit: 3, printable_limit: 80)}"}
    end
  end

  defp attempt(run) do
    run.()
  rescue
    error -> {:error, error}
  end

  defp tenant_required?(%Ash.Error.Invalid.TenantRequired{}), do: true

  defp tenant_required?(%{errors: errors}) when is_list(errors),
    do: Enum.any?(errors, &tenant_required?/1)

  defp tenant_required?(_error), do: false

  defp resources(domains, opts) do
    Keyword.get_lazy(opts, :resources, fn ->
      for domain <- domains,
          resource <- Ash.Domain.Info.resources(domain),
          isolated?(resource),
          uniq: true,
          do: resource
    end)
  end

  defp isolated?(resource) do
    Ash.Resource.Info.multitenancy_strategy(resource) in [:attribute, :context] or
      Spark.Dsl.Extension.get_opt(resource, [:tenant_isolation], :isolated?, nil) == true
  end

  defp empty(what, domains, skipped) do
    flunk(
      "#{what} in #{inspect(domains)}, so the run proved nothing." <>
        Enum.map_join(skipped, fn {resource, reason} ->
          "\n  skipped #{inspect(resource)}: #{reason}"
        end)
    )
  end

  defp plan(resource, skip, inputs) do
    create = Ash.Resource.Info.primary_action(resource, :create) || first(resource, :create)

    cond do
      reason = List.keyfind(skip, resource, 0) ->
        [{:skipped, resource, elem(reason, 1)}]

      is_nil(create) ->
        [{:skipped, resource, "no create action to seed a row with"}]

      true ->
        for action <- Ash.Resource.Info.actions(resource),
            action.type in @actions,
            do: plan(resource, create, action, inputs)
    end
  end

  defp plan(resource, create, action, inputs) do
    case generate(resource, action, inputs) do
      {:ok, input} -> {:proof, resource, create, action, input}
      {:error, reason} -> {:skipped, resource, reason}
    end
  end

  defp under(tables, half, proofs, scope, tenants) do
    prove = fn -> Map.new(proofs, &{&1, reaches(&1, scope, tenants)}) end

    Enum.reduce(tables, prove, fn {repo, modes}, inner ->
      fn -> secured(repo, modes, half, inner) end
    end).()
  end

  defp secured(repo, modes, half, fun) do
    fun =
      case modes do
        %{"owner_role" => [_ | _] = tables, owner: owner} ->
          fn -> RowLevelSecurity.as_owner(repo, owner, tables, half, fun) end

        _modes ->
          fun
      end

    case modes do
      %{"owned" => [_ | _] = tables} -> apply(RowLevelSecurity, half, [repo, tables, fun])
      _modes -> fun.()
    end
  end

  defp modes({repo, names}, owner_role) do
    %{rows: rows} = repo.query!(@table_modes, [names, owner_role])

    if Enum.any?(rows, fn [_table, _mode, exempt] -> exempt end) do
      raise ArgumentError,
            "the test database's role bypasses row-level security, so no policy would bind it"
    end

    modes =
      rows
      |> Enum.group_by(fn [_table, mode, _exempt] -> mode end, &hd/1)
      |> Map.put(:owner, owner_role)

    case modes["refused"] do
      nil ->
        {repo, modes}

      refused ->
        flunk(
          "tenant isolation: the run's role can neither alter nor finds row-level security " <>
            "enabled and forced on #{Enum.join(refused, ", ")}. Enable and force row-level " <>
            "security on it (ALTER TABLE ... ENABLE ROW LEVEL SECURITY, FORCE ROW LEVEL SECURITY), " <>
            "or name a role that owns it, and that the run's role may SET ROLE to, as `owner_role:`."
        )
    end
  end

  defp verdict({:proof, resource, _create, action, _input}, own, other, enforced) do
    case {own, other} do
      {_own, {:ok, true}} ->
        {:leak, resource, action.name, action.type}

      {{:ok, true}, {:ok, other}} when other in [false, :forbidden] ->
        {:checked, resource, action.name}

      {{:error, reason}, _other} ->
        {:skipped, resource, reason}

      {_own, {:error, reason}} ->
        {:skipped, resource, reason}

      {{:ok, :forbidden}, _other} ->
        {:skipped, resource, "#{inspect(action.name)} is forbidden to the run's actor"}

      {{:ok, false}, _other} when action.type == :read ->
        {:hidden, resource, action.name}

      {{:ok, false}, _other} ->
        {:skipped, resource, unreached(resource, action, enforced)}
    end
  end

  defp unreached(resource, action, enforced) do
    with_policies = if repo(resource) in enforced, do: " with row-level security on", else: ""
    "#{inspect(action.name)} does not reach its own tenant's row" <> with_policies
  end

  defp reaches({:proof, resource, create, action, input}, scope, tenants) do
    with {:ok, row} <- seed(resource, create, tenants) do
      run(action, resource, row, input, scope)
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
    |> Keyword.put(:owner_role, LagrangeTestKit.Database.owner_role())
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

    tenant =
      if Ash.Resource.Info.attribute(resource, attribute), do: [{attribute, tenants.id}], else: []

    with {:ok, input} <- generate(resource, create, tenants.inputs),
         {:ok, row} <-
           resource
           |> Ash.Changeset.for_create(create.name, input, tenants.own ++ @platform)
           |> Ash.Changeset.force_change_attributes(tenant)
           |> Ash.create(@platform) do
      {:ok, row}
    else
      {:error, reason} when is_binary(reason) ->
        {:error, reason}

      {:error, error} ->
        {:error, "could not seed a row through #{inspect(create.name)}: #{message(error)}"}
    end
  end

  defp run(%{type: :read, name: name} = action, resource, row, input, scope) do
    keys = Ash.Resource.Info.primary_key(resource)
    input = Map.merge(input, from_row(action, resource, row))

    case resource |> Ash.Query.for_read(name, input, scope) |> Ash.read() do
      {:ok, found} -> {:ok, Enum.any?(rows(found), &(Map.take(&1, keys) == Map.take(row, keys)))}
      {:error, %Ash.Error.Invalid{} = error} -> {:error, "#{inspect(name)}: #{message(error)}"}
      {:error, %Ash.Error.Forbidden{}} -> {:ok, :forbidden}
      {:error, _} -> {:ok, false}
    end
  end

  defp run(%{type: :update, name: name}, _resource, row, input, scope),
    do:
      {:ok, match?({:ok, _}, row |> Ash.Changeset.for_update(name, input, scope) |> Ash.update())}

  defp run(%{type: :destroy, name: name}, _resource, row, input, scope),
    do:
      {:ok, row |> Ash.Changeset.for_destroy(name, input, scope) |> Ash.destroy() |> destroyed?()}

  defp from_row(action, resource, row) do
    for %{name: name} <- action.arguments,
        Ash.Resource.Info.attribute(resource, name),
        into: %{},
        do: {name, Map.get(row, name)}
  end

  defp destroyed?(:ok), do: true
  defp destroyed?({:ok, _}), do: true
  defp destroyed?(_), do: false

  defp rows(%{results: results}), do: results
  defp rows(results) when is_list(results), do: results
  defp rows(nil), do: []
  defp rows(row), do: [row]

  defp generate(resource, action, inputs \\ %{}) do
    overrides = Map.get(inputs, {resource, action.name}, %{})
    {:ok, resource |> Ash.Generator.action_input(action.name, overrides) |> Enum.at(0)}
  rescue
    error -> {:error, "cannot generate input for #{inspect(action.name)}: #{message(error)}"}
  end

  defp first(resource, type),
    do: Enum.find(Ash.Resource.Info.actions(resource), &(&1.type == type))

  defp message(error),
    do: error |> Exception.message() |> String.split("\n", trim: true) |> List.first()
end
