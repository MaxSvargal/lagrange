defmodule Lagrange.Product.InstallerTest do
  @moduledoc "`Lagrange.Product.Installer` writes an extension into a product (`platform/FR-074`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  alias Lagrange.Product.Installer

  defmodule Keyed do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys,
      do: [{:keyed_app, Keyed, [rate: [type: :integer, default: 3], url: [type: :string]]}]
  end

  defmodule Routed do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def routes, do: quote(do: get("/routed", RoutedController, :index))
  end

  @product """
  defmodule Test.Product do
    use Lagrange.Product

    identity do
      name("Test")
      currency(:usd)
    end
  end
  """

  @router """
  defmodule TestWeb.Router do
    use Phoenix.Router
    import LagrangeWeb.Shell.Router

    shell_pipelines otp_app: :lagrange_kernel
  end
  """

  defp project(files \\ %{}),
    do: test_project(files: Map.put_new(files, "lib/test/product.ex", @product))

  @tag subject: "Lagrange.Product.Installer.install/2/a-product-without-a-section-gets-one"
  test "a product without a section gets one holding the extension" do
    project()
    |> Installer.install(Keyed)
    |> assert_has_patch("lib/test/product.ex", """
    + |  extensions do
    + |    extension(Lagrange.Product.InstallerTest.Keyed)
    + |  end
    """)
  end

  @tag subject:
         "Lagrange.Product.Installer.install/2/writes-each-defaulted-key-the-product-does-not-set"
  test "writes each config key with a default into runtime.exs, and leaves one the product sets" do
    igniter = Installer.install(project(), Keyed)

    runtime =
      igniter.rewrite |> Rewrite.source!("config/runtime.exs") |> Rewrite.Source.get(:content)

    assert runtime =~ "config :keyed_app, Lagrange.Product.InstallerTest.Keyed, rate: 3"
    refute runtime =~ "url"

    project(%{
      "config/config.exs" =>
        "import Config\nconfig :keyed_app, Lagrange.Product.InstallerTest.Keyed, rate: 7\n"
    })
    |> Installer.install(Keyed)
    |> assert_unchanged("config/runtime.exs")
  end

  @tag subject: "Lagrange.Product.Installer.install/2/a-second-run-changes-nothing"
  test "a second run changes nothing" do
    project(%{"lib/test_web/router.ex" => @router})
    |> Installer.install(Keyed)
    |> Installer.install(Routed)
    |> apply_igniter!()
    |> Installer.install(Keyed)
    |> Installer.install(Routed)
    |> assert_unchanged()
  end

  @tag subject: "Lagrange.Product.Installer.install/2/mounts-the-routes-in-a-shell-router"
  test "an extension with routes mounts lagrange_routes in a shell router, and warns without one" do
    for router <- [@router, String.replace(@router, " otp_app: :lagrange_kernel", "()")] do
      project(%{"lib/test_web/router.ex" => router})
      |> Installer.install(Routed)
      |> assert_has_patch("lib/test_web/router.ex", """
      + |  lagrange_routes()
      """)
    end

    bare = "defmodule TestWeb.Router do\n  use Phoenix.Router\nend\n"

    project(%{"lib/test_web/router.ex" => bare})
    |> Installer.install(Routed)
    |> assert_unchanged("lib/test_web/router.ex")
    |> assert_has_warning(&(&1 =~ "shell_pipelines"))
  end

  @tag subject: "Lagrange.Product.Installer.install/2/warns-without-a-product"
  test "a project without a product declaration gets a warning, not a failure" do
    test_project()
    |> Installer.install(Keyed)
    |> assert_has_warning(&(&1 =~ "No module uses Lagrange.Product"))
  end
end
