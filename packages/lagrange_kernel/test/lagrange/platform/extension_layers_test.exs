defmodule Lagrange.Platform.ExtensionLayersTest do
  # Sync: node_global, app_env -- `Declaration.load!/0` writes a persistent term and the product is app env.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.Migrations
  alias Lagrange.Product.Declaration

  defmodule Repo do
    def config,
      do:
        Lagrange.Config.get_env(:lagrange_platform, :layers_test_repo, otp_app: :lagrange_kernel)
  end

  defmodule Notes do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def migrations_path, do: "/extensions/notes/migrations"

    @impl Lagrange.Extension
    def tenant_content, do: [Lagrange.Platform.TestSupport.Notes]
  end

  defmodule Registers do
    use Lagrange.Product

    identity do
      name("Registers")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Platform.ExtensionLayersTest.Notes)
    end
  end

  setup do
    on_exit(fn -> Declaration.load!() end)
  end

  defp own, do: Application.app_dir(:lagrange_kernel, "priv/repo/migrations")

  @tag subject: "Lagrange.Platform.Migrations/old-keys-keep-their-layers"
  test "a product with only the old keys keeps its migration layers" do
    assert Migrations.paths(Repo) == [own()]

    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      layers_test_repo: [
        otp_app: :lagrange_kernel,
        migration_apps: [:lagrange_resource, :lagrange_kernel]
      ]
    })

    assert Migrations.paths(Repo) == [
             Application.app_dir(:lagrange_resource, "priv/repo/migrations"),
             own()
           ]
  end

  @tag subject: "Lagrange.Platform.Migrations/lagrange-platform-stands-for-the-split-layers"
  test "a product naming :lagrange_platform, absent or present, migrates the split layers it holds" do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      layers_test_repo: [
        otp_app: :lagrange_platform,
        migration_apps: [:lagrange_resource, :lagrange_platform]
      ]
    })

    assert Migrations.paths(Repo) == [
             Application.app_dir(:lagrange_resource, "priv/repo/migrations"),
             own()
           ]
  end

  @tag subject: "Lagrange.Platform.Migrations/registered-extensions-give-the-layers"
  test "a product with an extensions section migrates the kernel, each extension, then its own" do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{product: Registers})

    assert Migrations.paths(Repo) == [own(), "/extensions/notes/migrations"]
  end

  @tag subject: "Lagrange.Tenancy.Content/registered-extension-tenant-content"
  test "a registered extension's tenant content is removed with the tenant" do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{product: Registers})
    LagrangeTestKit.Config.without_config(:lagrange_platform, [:tenant_content_domains])
    Declaration.load!()

    notes = Ash.Domain.Info.resources(Lagrange.Platform.TestSupport.Notes)

    assert Enum.any?(Lagrange.Tenancy.Content.resources(), fn {resource, _key} ->
             resource in notes
           end)
  end
end
