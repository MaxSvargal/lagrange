defmodule Lagrange.Storage.PackageDefaultsTest do
  @moduledoc "A package's domains and participants follow the extensions a product declares (`platform/FR-085`)."
  use ExUnit.Case, async: true

  alias Lagrange.Tenancy.Lifecycle

  defmodule Other do
    @moduledoc false
    @behaviour Lagrange.Extension
  end

  defmodule Stored do
    use Lagrange.Product

    identity do
      name("Stored")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Storage.Extension)
    end
  end

  defmodule Unstored do
    use Lagrange.Product

    identity do
      name("Unstored")
      currency(:usd)
    end

    extensions do
      extension(Other)
    end
  end

  defmodule Undeclared do
    use Lagrange.Product

    identity do
      name("Undeclared")
      currency(:usd)
    end
  end

  defp product(module),
    do: LagrangeTestKit.Config.with_config(:lagrange_kernel, %{product: module})

  @tag scenario: "platform/FR-085/S2"
  test "a product declaring storage with no ash_domains row holds the storage domains" do
    product(Stored)

    assert Application.fetch_env!(:lagrange_storage, :ash_domains) == [Lagrange.Assets]

    assert [] =
             for(
               {:lagrange_storage, settings} <-
                 Config.Reader.read!("config/config.exs", env: :test),
               Keyword.has_key?(settings, :ash_domains),
               do: settings
             )

    assert Lagrange.Assets in Lagrange.Config.ash_domains()
    assert Lagrange.Storage.TenantLifecycle in Lifecycle.participants()
  end

  @tag subject: "Lagrange.Config.ash_domains/0/leaves-out-a-chosen-extension-not-registered"
  test "a product whose section leaves storage out holds neither its domains nor its participant" do
    product(Unstored)

    refute Lagrange.Assets in Lagrange.Config.ash_domains()
    refute Lagrange.Assets in Lagrange.Config.ash_domains(:lagrange_storage)
    refute Lagrange.Storage.TenantLifecycle in Lifecycle.participants()
    assert Lagrange.Accounts in Lagrange.Config.ash_domains()
  end

  @tag subject: "Lagrange.Config.ash_domains/0/a-product-with-no-section-keeps-every-default"
  test "a product with no extensions section keeps storage" do
    product(Undeclared)

    assert Lagrange.Assets in Lagrange.Config.ash_domains()
    assert Lagrange.Storage.TenantLifecycle in Lifecycle.participants()
  end

  @tag subject: "Lagrange.Tenancy.Lifecycle.participants/0/config-overrides-the-gathered-list"
  test "the kernel's config replaces the gathered participants, and accounts run before metering" do
    product(Stored)

    gathered = Lifecycle.participants()

    assert Enum.find_index(gathered, &(&1 == Lagrange.Accounts.TenantLifecycle)) <
             Enum.find_index(gathered, &(&1 == Lagrange.Metering.TenantLifecycle))

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      Lifecycle => [participants: [Lagrange.Metering.TenantLifecycle]]
    })

    assert Lifecycle.participants() == [Lagrange.Metering.TenantLifecycle]
  end

  @tag subject: "Lagrange.Assets.Asset/project-resource-defaults-in-the-package"
  test "an asset's project resource and table answer from the package" do
    assert Lagrange.Assets.Asset.project_table() == "hosting_projects"

    parents =
      for policy <- Ash.Policy.Info.policies(Lagrange.Assets.Asset),
          %{check_module: Lagrange.Scope.Checks.OwnsParent, check_opts: opts} <- policy.policies,
          do: opts[:parent]

    assert Lagrange.Platform.Standalone.Project in parents
  end
end
