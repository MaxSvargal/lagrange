defmodule LagrangeTestKit.TenantContent do
  @moduledoc """
  Holds a product's tenant resources to the `tenant_content` declaration
  (`tenancy/FR-036`): which of its organizations' rows the platform exports
  and removes when an organization leaves, and which the product offboards
  itself.

      test "every tenant resource declares its offboarding" do
        LagrangeTestKit.TenantContent.assert_declared()
      end
  """
  @moduledoc tier: :public
  @compile {:no_warn_undefined, [Lagrange.Config, Lagrange.Tenancy.Lifecycle]}

  import ExUnit.Assertions, only: [flunk: 1]

  @keys [:tenant_id, :owner_ref, :tenant_ref]
  @lifecycle Lagrange.Tenancy.Lifecycle

  @doc """
  Fails, naming each resource of `domains`, when a resource with a
  `tenant_id`, `owner_ref` or `tenant_ref` attribute or attribute
  multitenancy declares no `tenant_content`, and when a resource declares
  `offboarding :product` while no lifecycle participant
  (`Lagrange.Tenancy.Lifecycle.participants/0`) exports `purge/1`.
  `domains` defaults to the product's configured Ash domains.
  """
  @spec assert_declared([module()]) :: :ok
  def assert_declared(domains \\ Lagrange.Config.ash_domains()) do
    resources = domains |> Enum.flat_map(&Ash.Domain.Info.resources/1) |> Enum.uniq()

    undeclared =
      for resource <- resources,
          columns = organization_columns(resource),
          columns != [],
          not declared?(resource),
          do: "  #{inspect(resource)} (#{Enum.join(columns, ", ")}) declares no `tenant_content`"

    offboarded = Enum.filter(resources, &product_offboarded?/1)

    unremoved =
      if offboarded == [] or Enum.any?(participants(), &purges?/1) do
        []
      else
        Enum.map(
          offboarded,
          &"  #{inspect(&1)} declares `offboarding :product`, and no lifecycle participant implements `purge/1` to remove its rows"
        )
      end

    case undeclared ++ unremoved do
      [] ->
        :ok

      problems ->
        flunk("""
        tenant resources that have not decided who offboards their rows (`tenancy/FR-036`):
        #{Enum.join(problems, "\n")}

        Declare `tenant_content` with `key`, and either let the platform remove the rows,
        give `kept` a reason, or declare `offboarding :product` with an `offboarding_reason`
        and a lifecycle participant whose `purge/1` removes them.
        """)
    end
  end

  defp organization_columns(resource) do
    named = for key <- @keys, Ash.Resource.Info.attribute(resource, key), do: key

    multitenant =
      if Ash.Resource.Info.multitenancy_strategy(resource) == :attribute,
        do: [Ash.Resource.Info.multitenancy_attribute(resource)],
        else: []

    Enum.uniq(named ++ multitenant)
  end

  defp declared?(resource),
    do: Spark.Dsl.Extension.get_opt(resource, [:tenant_content], :key, nil) != nil

  defp product_offboarded?(resource),
    do: Spark.Dsl.Extension.get_opt(resource, [:tenant_content], :offboarding, nil) == :product

  defp participants do
    if Code.ensure_loaded?(@lifecycle),
      do: @lifecycle.participants(),
      else: LagrangeTestKit.Config.get_env(:lagrange_kernel, @lifecycle, [])[:participants] || []
  end

  defp purges?(participant),
    do: Code.ensure_loaded?(participant) and function_exported?(participant, :purge, 1)
end
