defmodule LagrangeGen.GateDefaultsTest do
  # guards: LagrangeGen.GateDefaults
  # Sync: node_cwd -- each case loads a fixture product, which changes the working directory and the Mix project.
  use ExUnit.Case, async: false

  alias LagrangeGen.GateDefaults

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp package(clone, app, module) do
    dir = Path.join([clone, "packages", to_string(app)])
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{inspect(module)}.MixProject do
      use Mix.Project
      def project, do: [app: #{inspect(app)}, version: "0.1.0"]
    end
    """)
  end

  defp product(dir, name) do
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule #{inspect(name)}.MixProject do
      use Mix.Project
      @lagrange "../framework-clone"

      def project do
        [
          app: :gate_defaults_shop,
          version: "0.1.0",
          deps: [
            {:lagrange_kernel, path: "\#{@lagrange}/packages/lagrange_kernel"},
            {:lagrange_resource, path: "\#{@lagrange}/packages/lagrange_resource"}
          ]
        ]
      end
    end
    """)
  end

  @tag scenario: "gates/FR-067/S4"
  test "the rows follow a checkout outside deps/lagrange, relative to the product root", %{
    tmp_dir: tmp
  } do
    clone = Path.join(tmp, "framework-clone")
    shop = Path.join(tmp, "shop")
    package(clone, :lagrange_kernel, GateDefaultsTest.Kernel)
    package(clone, :lagrange_resource, GateDefaultsTest.Resource)
    product(shop, GateDefaultsTest.Shop)

    rows = Mix.Project.in_project(:gate_defaults_shop, shop, fn _ -> GateDefaults.defaults() end)

    assert rows[:source_rules][:owner] == [
             module: Lagrange.Owner,
             file: "../framework-clone/packages/lagrange_resource/lib/lagrange/owner.ex"
           ]

    assert rows[:source_rules][:http] ==
             {Lagrange.Http, "../framework-clone/packages/lagrange_kernel/lib/lagrange/http.ex"}

    assert rows[:source_rules][:hygiene] == [rows: LagrangeGen.TestHygiene]
    refute Keyword.has_key?(rows[:source_rules], :stages)
    assert rows[:openspec] == [upstream: ["../framework-clone"]]
  end

  test "hex dependencies name files but no checkout" do
    rows = GateDefaults.rows("/shop", %{lagrange_kernel: "/shop/deps/lagrange_kernel"})

    assert rows[:source_rules][:http] ==
             {Lagrange.Http, "deps/lagrange_kernel/lib/lagrange/http.ex"}

    refute Keyword.has_key?(rows, :openspec)
    refute Keyword.has_key?(rows[:source_rules], :owner)
  end
end
