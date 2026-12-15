defmodule LagrangeGen.DomainBoundaryTest do
  @moduledoc """
  `verification/FR-1252`: a generated domain is a boundary that exports the
  resources its code interface admits, and a call past it is a warning of
  the boundary compiler, which fails a commit.
  """
  # protects: verification/FR-1252
  use ExUnit.Case, async: true

  alias LagrangeGen.Boundaries

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @tag subject: "verification/FR-1252/S1/do-not-intern-recipe-names"
  test "a generated boundary exports the resource without interning its names" do
    suffix = Integer.to_string(System.unique_integer([:positive]))
    entity = "BoundaryItem" <> suffix
    query = "list_boundary_items_" <> suffix

    source = """
    defmodule Shop.Sales do
      use Ash.Domain, otp_app: :shop
      resources do
        resource Shop.Sales.#{entity} do
          define :#{query}, action: :read
        end
      end
    end
    """

    for name <- [entity, query],
        do: assert_raise(ArgumentError, fn -> String.to_existing_atom(name) end)

    declared = Boundaries.declare(source)
    assert declared =~ "  use Boundary, top_level?: true, exports: [#{entity}]"
    assert Boundaries.declare(declared) == declared

    for name <- [entity, query],
        do: assert_raise(ArgumentError, fn -> String.to_existing_atom(name) end)
  end

  @tag subject: "verification/FR-1252/S1/keyword-resource-interface"
  test "keyword and block interfaces export the same resource" do
    for interface <- [
          "resource Shop.Stock.Item, do: define(:list_items, action: :read)",
          "resource Shop.Stock.Item do\n      define :list_items, action: :read\n    end"
        ] do
      source = """
      defmodule Shop.Stock do
        use Ash.Domain
        resources do
          #{interface}
        end
      end
      """

      assert Boundaries.declare(source) =~ "exports: [Item]"
    end
  end

  @sales """
  defmodule Shop.Sales do
    @moduledoc "Orders."

    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource Shop.Sales.Order
    end

    def order_count, do: Ash.count!(Shop.Sales.Order, authorize?: false)
  end
  """

  @stock """
  defmodule Shop.Stock do
    @moduledoc "Items."

    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource Shop.Stock.Item do
        define :list_items, action: :read
      end

      resource Shop.Stock.Count
    end
  end
  """

  defp resource(domain, name),
    do: """
    defmodule #{domain}.#{name} do
      use Ash.Resource, domain: #{domain}, data_layer: Ash.DataLayer.Ets

      attributes do
        uuid_primary_key :id
      end

      actions do
        defaults [:read]
      end
    end
    """

  defp call(body),
    do: """
    defmodule Shop.Stock.Level do
      def sold, do: #{body}
    end
    """

  describe "verification/FR-1252/S1" do
    @describetag scenario: "verification/FR-1252/S1"

    @tag subject: "verification/FR-1252/S1/the-exports"
    test "a domain exports the resources with a define and no other" do
      assert Boundaries.declare(@sales) =~
               "  use Boundary, top_level?: true, exports: []\n  use Ash.Domain"

      assert Boundaries.declare(@stock) =~ "exports: [Item]\n"
    end

    @tag subject: "verification/FR-1252/S1/a-cross-domain-call"
    test "a direct call of another domain's resource is a warning naming both modules, and the compile fails",
         %{tmp_dir: dir} do
      {output, status} = compile(dir, call("Shop.Sales.Order.spark_dsl_config()"))

      assert output =~ "Shop.Sales.Order is not exported by its owner boundary Shop.Sales"
      assert output =~ "lib/shop/stock/level.ex:2"
      assert status != 0
    end

    @tag subject: "verification/FR-1252/S1/an-undeclared-dependency"
    test "a call between two domains neither of which names the other fails naming both", %{
      tmp_dir: dir
    } do
      {output, status} = compile(dir, call("Shop.Sales.order_count()"), "")
      assert output =~ ~r/forbidden reference to Shop\.Sales\b/
      assert output =~ "from Shop.Stock to Shop.Sales"
      assert status != 0
    end
  end

  describe "verification/FR-1252/S2" do
    @describetag scenario: "verification/FR-1252/S2"

    @tag subject: "verification/FR-1252/S2/through-the-code-interface"
    test "a call of another domain's code interface reports nothing", %{tmp_dir: dir} do
      {output, status} = compile(dir, call("Shop.Sales.order_count()"))
      refute output =~ "warning"
      assert status == 0
    end
  end

  describe "the generators" do
    @tag subject: "verification/FR-1252/what-a-person-added-stays"
    test "a second run widens the exports and keeps what a person wrote on the line" do
      declared =
        @stock
        |> Boundaries.declare()
        |> String.replace("exports: [Item]", "deps: [Shop.Sales], exports: [Item, Count]")

      grown =
        String.replace(
          declared,
          "    resource Shop.Stock.Count\n",
          "    resource Shop.Stock.Move do\n      define :list_moves, action: :read\n    end\n"
        )

      assert Boundaries.declare(declared) == declared
      assert Boundaries.declare(grown) =~ "deps: [Shop.Sales], exports: [Item, Count, Move]"

      opt_out =
        String.replace(
          @sales,
          "  use Ash.Domain",
          "  use Boundary, check: [in: false, out: false]\n  use Ash.Domain"
        )

      assert Boundaries.declare(opt_out) == opt_out
    end

    @tag subject: "verification/FR-1252/the-entity-generator"
    test "an entity's domain is a boundary that exports it" do
      domain =
        Igniter.Test.test_project()
        |> Igniter.compose_task("lagrange_gen.gen.backend", [])
        |> Igniter.compose_task("lagrange_gen.gen.entity", ["Note", "body:string"])
        |> Map.fetch!(:rewrite)
        |> Rewrite.source!("lib/test/content.ex")
        |> Rewrite.Source.get(:content)

      assert domain =~ "use Boundary, top_level?: true, exports: [Note]"
    end

    @tag subject: "verification/FR-1252/the-materialized-domain"
    test "a planned application's domain, its root and its compiler" do
      files =
        %{
          "render" => "live",
          "entities" => [
            %{"name" => "Deal", "fields" => [%{"name" => "title", "type" => "string"}]}
          ]
        }
        |> LagrangeGen.Plan.new()
        |> LagrangeGen.Plan.render(app: "tasks")

      assert files["lib/tasks/content.ex"] =~ "use Boundary, top_level?: true, exports: [Deal]"

      base = LagrangeGen.Base.files("shop_floor", "live")
      assert base["mix.exs"] =~ "compilers: [:boundary | Mix.compilers()]"
      assert base["lib/shop_floor.ex"] =~ "use Boundary, check: [in: false, out: false]"
      assert base["lib/shop_floor_web.ex"] =~ "use Boundary, check: [in: false, out: false]"
    end
  end

  # One project of the two domains and `extra`, compiled by the boundary
  # compiler over this suite's own build of Ash.
  defp compile(dir, extra, deps \\ "deps: [Shop.Sales], ") do
    files = %{
      "mix.exs" => """
      defmodule Shop.MixProject do
        use Mix.Project

        def project,
          do: [
            app: :shop,
            version: "0.1.0",
            compilers: [:boundary | Mix.compilers()],
            prune_code_paths: false,
            deps: []
          ]

        def application, do: [extra_applications: [:logger]]
      end
      """,
      "config/config.exs" =>
        "import Config\nconfig :ash, default_string_length_count: :codepoints\n",
      "lib/shop.ex" => "defmodule Shop do\n  use Boundary, check: [in: false, out: false]\nend\n",
      "lib/shop/sales.ex" => Boundaries.declare(@sales),
      "lib/shop/stock.ex" =>
        @stock |> Boundaries.declare() |> String.replace("exports:", deps <> "exports:"),
      "lib/shop/order.ex" => resource("Shop.Sales", "Order"),
      "lib/shop/item.ex" => resource("Shop.Stock", "Item"),
      "lib/shop/count.ex" => resource("Shop.Stock", "Count"),
      "lib/shop/stock/level.ex" => extra
    }

    for {path, source} <- files do
      path = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, source)
    end

    libs = :lagrange_gen |> :code.lib_dir() |> Path.dirname()

    System.cmd("mix", ["compile", "--warnings-as-errors", "--no-deps-check"],
      cd: dir,
      env: [
        {"MIX_ENV", "test"},
        {"ERL_LIBS", libs},
        {"MIX_DEPS_PATH", nil},
        {"MIX_BUILD_PATH", nil},
        {"GATEHOUSE_ACTOR", nil}
      ],
      stderr_to_stdout: true
    )
  end
end
