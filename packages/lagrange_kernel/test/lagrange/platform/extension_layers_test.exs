defmodule Lagrange.Platform.ExtensionLayersTest do
  @moduledoc "Which migration layers a repo runs (`platform/FR-047`, `platform/FR-072`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Migrations

  defmodule Repo do
    def config,
      do:
        Lagrange.Config.get_env(:lagrange_platform, :layers_test_repo, otp_app: :lagrange_kernel)
  end

  defmodule Notes do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def migrations_path, do: "/extensions/notes/migrations"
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

  defmodule Silent do
    use Lagrange.Product

    identity do
      name("Silent")
      currency(:usd)
    end
  end

  defp own, do: Application.app_dir(:lagrange_kernel, "priv/repo/migrations")
  defp resource, do: Application.app_dir(:lagrange_resource, "priv/repo/migrations")

  @tag subject: "Lagrange.Platform.Migrations/migration-apps-name-the-layers"
  test "a repo naming its layers migrates those" do
    with_config(:lagrange_kernel, product: Registers)

    with_config(:lagrange_platform,
      layers_test_repo: [
        otp_app: :lagrange_kernel,
        migration_apps: [:lagrange_resource, :lagrange_kernel]
      ]
    )

    assert Migrations.paths(Repo) == [resource(), own()]
  end

  @tag subject: "Lagrange.Platform.Migrations/lagrange-platform-stands-for-the-split-layers"
  test "naming :lagrange_platform migrates the split layers present" do
    with_config(:lagrange_platform,
      layers_test_repo: [
        otp_app: :lagrange_platform,
        migration_apps: [:lagrange_resource, :lagrange_platform]
      ]
    )

    assert Migrations.paths(Repo) == [resource(), own()]
  end

  @tag subject: "Lagrange.Platform.Migrations/a-repo-with-no-product-migrates-its-own"
  test "a repo with no product migrates its own layer" do
    with_config(:lagrange_kernel, product: nil)

    assert Migrations.paths(Repo) == [own()]
  end

  @tag subject: "platform/FR-072/an-extensions-section-gives-the-layers"
  test "a product with a section migrates the kernel, each extension, then its own" do
    with_config(:lagrange_kernel, product: Registers)
    with_config(:lagrange_platform, layers_test_repo: [otp_app: :lagrange_resource])

    assert Migrations.paths(Repo) == [own(), "/extensions/notes/migrations", resource()]
  end

  @tag subject: "platform/FR-072/S6/no-section-migrates-the-kernel"
  test "a product with no section still migrates the kernel below its own" do
    with_config(:lagrange_kernel, product: Silent)
    with_config(:lagrange_platform, layers_test_repo: [otp_app: :lagrange_resource])

    paths = Migrations.paths(Repo)

    assert hd(paths) == own()
    assert List.last(paths) == resource()
  end
end
