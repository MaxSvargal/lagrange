defmodule LagrangeTestKit.Seed do
  @moduledoc """
  Rows for a test without walking the actions that make them in production
  (`testing/FR-055`): every attribute a row cannot be saved without gets a
  sample value, the test's own values go over them, and the row is written
  through `Ash.Seed`, so no action, change or policy runs. An attribute an
  identity covers gets a fresh value each time (`testing/FR-071`). A tenant
  row is written as its tenant under row-level security (`testing/FR-1087`).
  """

  @doc """
  Writes one `resource` row with `attrs` over a sample of each required
  attribute. With `tenant:` the row is written as that tenant: its
  multitenancy attribute holds it, and the tenant setting of
  `LagrangeTestKit.TenantIsolation` holds it for this write only. Without
  `tenant:`, a tenant resource whose table's row-level security binds the
  run's role raises before writing, naming the resource and `tenant:`.

      seed!(MyApp.Note, [title: "Pinned"], tenant: tenant_id)
  """
  @spec seed!(Ash.Resource.t(), map() | keyword(), keyword()) :: Ash.Resource.record()
  def seed!(resource, attrs \\ %{}, opts \\ []) do
    attrs = Map.merge(required(resource), Map.new(attrs))

    case Keyword.fetch(opts, :tenant) do
      {:ok, tenant} ->
        write = fn ->
          Ash.Seed.seed!(resource, with_tenant(attrs, resource, tenant), tenant: tenant)
        end

        if repo = repo(resource), do: as_tenant(repo, tenant, write), else: write.()

      :error ->
        refuse_bound!(resource)
        Ash.Seed.seed!(resource, attrs)
    end
  end

  @bound """
  SELECT c.relrowsecurity
         AND (c.relforcerowsecurity OR NOT pg_has_role(current_user, c.relowner, 'USAGE'))
         AND NOT (SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user)
  FROM pg_class c
  WHERE c.relname = $1 AND pg_table_is_visible(c.oid)
  """

  defp refuse_bound!(resource) do
    with strategy when not is_nil(strategy) <- Ash.Resource.Info.multitenancy_strategy(resource),
         repo when not is_nil(repo) <- repo(resource),
         table when is_binary(table) <-
           Spark.Dsl.Extension.get_opt(resource, [:postgres], :table, nil),
         %{rows: [[true]]} <- repo.query!(@bound, [table]) do
      raise ArgumentError,
            "seed!: #{inspect(resource)} is a tenant resource whose table #{table} has " <>
              "row-level security that binds the run's role; pass `tenant:` to write as a tenant"
    end

    :ok
  end

  defp with_tenant(attrs, resource, tenant) do
    case Ash.Resource.Info.multitenancy_attribute(resource) do
      nil -> attrs
      attribute -> Map.put(attrs, attribute, tenant)
    end
  end

  defp as_tenant(repo, tenant, fun) do
    setting = LagrangeTestKit.TenantIsolation.settings().setting

    {:ok, record} =
      repo.transaction(fn ->
        %{rows: [[before]]} = repo.query!("SELECT current_setting($1, true)", [setting])
        repo.query!("SELECT set_config($1, $2, true)", [setting, to_string(tenant)])
        record = fun.()
        repo.query!("SELECT set_config($1, $2, true)", [setting, before])
        record
      end)

    record
  end

  defp repo(resource) do
    case Spark.Dsl.Extension.get_opt(resource, [:postgres], :repo, nil) do
      fun when is_function(fun, 2) -> fun.(resource, :mutate)
      repo -> repo
    end
  end

  @doc false
  @spec required(Ash.Resource.t()) :: map()
  def required(resource) do
    unique = resource |> Ash.Resource.Info.identities() |> Enum.flat_map(& &1.keys)

    for attribute <- Ash.Resource.Info.public_attributes(resource),
        required?(attribute),
        into: %{},
        do: {attribute.name, sample(attribute, attribute.name in unique)}
  end

  defp required?(%{allow_nil?: false, default: nil, generated?: false, primary_key?: false}),
    do: true

  defp required?(_optional), do: false

  defp sample(%{type: Ash.Type.Atom, constraints: constraints}, _unique?),
    do: hd(constraints[:one_of] || [:sample])

  defp sample(%{type: type}, true) when type in [Ash.Type.String, Ash.Type.CiString],
    do: "sample-#{System.unique_integer([:positive])}"

  defp sample(%{type: Ash.Type.Integer}, true), do: System.unique_integer([:positive])
  defp sample(%{type: type}, _unique?), do: value(type)

  defp value(Ash.Type.Integer), do: 1
  defp value(Ash.Type.Float), do: 1.5
  defp value(Ash.Type.Decimal), do: Decimal.new("1.5")
  defp value(Ash.Type.Boolean), do: true
  defp value(Ash.Type.Date), do: ~D[2026-01-01]
  defp value(Ash.Type.UtcDatetime), do: ~U[2026-01-01 00:00:00Z]
  defp value(Ash.Type.UtcDatetimeUsec), do: ~U[2026-01-01 00:00:00.000000Z]
  defp value(_text), do: "Sample"
end
