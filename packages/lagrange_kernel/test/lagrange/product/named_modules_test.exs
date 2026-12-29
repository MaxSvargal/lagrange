defmodule Lagrange.Product.NamedModulesTest do
  @moduledoc "`platform/FR-073/S4`: a product naming a framework module its pin removed is found from source."
  use ExUnit.Case, async: true

  alias Lagrange.Product.NamedModules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, path, source) do
    file = Path.join(root, path)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, source)
  end

  defp built(root, modules, process_name \\ :none) do
    build = Path.join(root, "_build/test/lib/lagrange_kit/ebin")
    File.mkdir_p!(build)

    for module <- modules do
      [{name, beam}] =
        Code.compile_string("""
        defmodule #{module} do
          def process, do: Process.whereis(#{inspect(process_name)})
        end
        """)

      File.write!(Path.join(build, "#{name}.beam"), beam)
      :code.delete(name)
      :code.purge(name)
    end

    Path.join(root, "_build/test")
  end

  @tag scenario: "platform/FR-073/S4"
  @tag subject: "platform/FR-073/S4/child-list-names-removed-module"
  test "a child list naming a removed module is found, with its path and line", %{tmp_dir: root} do
    write(root, "apps/shop_admin/lib/application.ex", """
    defmodule ShopAdmin.Application do
      def children do
        [LagrangeAdminWeb.Telemetry, LagrangeAdminWeb.AtlasLive.Feed.NamedModulesFixture]
      end
    end
    """)

    build = built(root, ["LagrangeAdminWeb.AtlasLive.Feed.NamedModulesFixture"])

    assert NamedModules.absent(root, build) == [
             {"apps/shop_admin/lib/application.ex", 3,
              "names LagrangeAdminWeb.Telemetry, which no compiled framework code knows"}
           ]
  end

  @tag subject: "Lagrange.Product.NamedModules/build-switch"
  test "a branch a build switch guards may name what only that build compiles", %{tmp_dir: root} do
    write(root, "lib/router.ex", """
    defmodule Shop.Router do
      if Application.compile_env(:shop, :test_routes) do
        def first, do: LagrangeWeb.OnlyInTest
      end

      if Mix.env() == :test, do: def(other, do: LagrangeWeb.AlsoOnlyInTest)

      if System.get_env("X"), do: def(third, do: Lagrange.Gone)
    end
    """)

    assert [{"lib/router.ex", 8, message}] = NamedModules.absent(root, built(root, []))
    assert message =~ "Lagrange.Gone"
  end

  @tag subject: "Lagrange.Product.NamedModules/config-value"
  test "a config value naming a removed module is found", %{tmp_dir: root} do
    write(root, "config/config.exs", "config :x, telemetry_modules: [Lagrange.Gone]\n")

    assert [{"config/config.exs", 1, message}] = NamedModules.absent(root, built(root, []))
    assert message =~ "Lagrange.Gone"
  end

  @tag subject: "Lagrange.Product.NamedModules/aliases"
  test "a namespace alias and a grouped alias answer for what exists", %{tmp_dir: root} do
    write(root, "lib/shop.ex", """
    defmodule Shop do
      alias LagrangeWeb.NamedModulesFixture
      alias LagrangeWeb.NamedModulesFixture.{Health, Gone}
      alias __MODULE__.Lagrange.Own
    end
    """)

    assert [{"lib/shop.ex", 3, message}] =
             NamedModules.absent(root, built(root, ["LagrangeWeb.NamedModulesFixture.Health"]))

    assert message =~ "LagrangeWeb.NamedModulesFixture.Gone"
  end

  @tag subject: "Lagrange.Product.NamedModules/a-process-name-the-framework-reads"
  test "a process name or config key framework code holds is known", %{tmp_dir: root} do
    write(
      root,
      "lib/shop.ex",
      "Task.Supervisor.start_child(Lagrange.NamedFixtureSupervisor, & &1)\n"
    )

    assert NamedModules.absent(
             root,
             built(root, ["Lagrange.NamedModulesFixture"], Lagrange.NamedFixtureSupervisor)
           ) == []
  end

  @tag subject: "Lagrange.Product.NamedModules/not-shipped"
  test "tests, dev and test config, and other products' names are not read", %{tmp_dir: root} do
    write(root, "test/support/case.ex", "LagrangeTestKit.Thing\n")
    write(root, "config/test.exs", "LagrangeTestKit.Thing\n")
    write(root, "config/dev.exs", "LagrangeTestKit.Thing\n")
    write(root, "lib/shop.ex", "Shop.Gone\n")

    assert NamedModules.absent(root, built(root, [])) == []
  end
end
