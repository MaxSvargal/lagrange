defmodule LagrangeTestKit.ProductMigrationsTest do
  @moduledoc """
  `start_platform/1` finds a product's migrations through its apps rather than the working
  directory (`testing/FR-920`). Each case runs the fixture's own `mix` in a child, because
  which apps a project has is what `Mix.Project` and `Mix.Dep` answer there.
  """
  # guards: an umbrella's web app, which has no migrations, still runs the product's
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @tag scenario: "testing/FR-920/S1"
  @tag subject: "testing/FR-920/S1/web-app-in-an-umbrella"
  test "a web app in an umbrella finds the product's migrations", %{tmp_dir: tmp} do
    umbrella(tmp)

    assert migrations(Path.join(tmp, "apps/shop_web"), "Shop.Product") == ["shop"]
  end

  @tag scenario: "testing/FR-920/S1"
  @tag subject: "testing/FR-920/S1/sibling-with-migrations"
  test "a sibling with migrations of its own finds both", %{tmp_dir: tmp} do
    umbrella(tmp)

    assert migrations(Path.join(tmp, "apps/shop_admin"), "Shop.Product") == ["shop", "shop_admin"]
  end

  @tag scenario: "testing/FR-920/S1"
  @tag subject: "testing/FR-920/S1/the-products-own-app"
  test "the product's own app in an umbrella finds only its own", %{tmp_dir: tmp} do
    umbrella(tmp)

    assert migrations(Path.join(tmp, "apps/shop"), "Shop.Product") == ["shop"]
  end

  @tag scenario: "testing/FR-920/S1"
  @tag subject: "testing/FR-920/S1/single-app"
  test "a single-app project finds its own", %{tmp_dir: tmp} do
    app(tmp, :shop, deps: "[]", migrations?: true, in_umbrella?: false)

    assert migrations(tmp, "Shop.Product") == ["shop"]
  end

  @tag scenario: "testing/FR-920/S1"
  @tag subject: "testing/FR-920/S1/no-migrations"
  test "a project with no migrations finds none", %{tmp_dir: tmp} do
    app(tmp, :shop, deps: "[]", migrations?: false, in_umbrella?: false)

    assert migrations(tmp, "Shop.Product") == []
  end

  defp umbrella(root) do
    File.write!(Path.join(root, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [apps_path: "apps", version: "0.1.0", deps: []]
    end
    """)

    app(Path.join(root, "apps/shop"), :shop, deps: "[]", migrations?: true, in_umbrella?: true)

    app(Path.join(root, "apps/shop_web"), :shop_web,
      deps: "[{:shop, in_umbrella: true}]",
      migrations?: false,
      in_umbrella?: true
    )

    app(Path.join(root, "apps/shop_admin"), :shop_admin,
      deps: "[{:shop, in_umbrella: true}]",
      migrations?: true,
      in_umbrella?: true
    )
  end

  defp app(root, app, opts) do
    paths =
      if opts[:in_umbrella?],
        do: ~s(build_path: "../../_build", deps_path: "../../deps", lockfile: "../../mix.lock",),
        else: ""

    File.mkdir_p!(Path.join(root, "lib"))

    File.write!(Path.join(root, "mix.exs"), """
    defmodule #{Macro.camelize("#{app}")}.MixProject do
      use Mix.Project
      def project, do: [app: :#{app}, version: "0.1.0", #{paths} deps: #{opts[:deps]}]
      def application, do: []
    end
    """)

    if app == :shop,
      do: File.write!(Path.join(root, "lib/product.ex"), "defmodule Shop.Product, do: nil\n")

    if opts[:migrations?] do
      migrations = Path.join(root, "priv/repo/migrations")
      File.mkdir_p!(migrations)
      File.write!(Path.join(migrations, "1_first.exs"), "")
    end
  end

  # The app each path belongs to, from `_build/<env>/lib/<app>/priv/repo/migrations`.
  defp migrations(cwd, product) do
    kit = :lagrange_test_kit |> :code.lib_dir() |> Path.join("ebin")

    code = """
    Code.prepend_path(#{inspect(to_string(kit))})
    IO.write(Enum.join(LagrangeTestKit.product_migrations(#{product}), "\\n"))
    """

    {output, 0} =
      System.cmd("mix", ["run", "--no-start", "-e", code],
        cd: cwd,
        env: [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}],
        stderr_to_stdout: true
      )

    output
    |> String.split("\n", trim: true)
    |> Enum.filter(&String.ends_with?(&1, "priv/repo/migrations"))
    |> Enum.map(&(&1 |> Path.split() |> Enum.at(-4)))
    |> Enum.sort()
  end
end
