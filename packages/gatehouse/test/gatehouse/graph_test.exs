defmodule Gatehouse.GraphTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Graph
  alias Gatehouse.Graph.{Baseline, Contexts, Layers, Migrations, References, Surface, Tree}

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    path
  end

  @contexts [
    {Shop.Orders, layer: :core, rank: 1, exports: [Shop.Orders]},
    {Shop.Basket, layer: :core, rank: 2, exports: [Shop.Basket, Shop.Basket.Line]},
    {Shop.Web, layer: :edge, rank: 1, exports: []}
  ]

  defp messages(edges, config),
    do: for(f <- Graph.violations(edges, config), do: {f.rule, f.message})

  describe "violations/2" do
    test "a context naming one of equal or higher rank in its layer is a rank finding" do
      found =
        messages([{Shop.Orders, Shop.Basket, 2}, {Shop.Basket, Shop.Orders, 1}],
          contexts: @contexts
        )

      assert {"rank", "Shop.Orders -> Shop.Basket (2): names a context of equal or higher rank"} in found
      refute Enum.any?(found, fn {_, m} -> m =~ "Shop.Basket -> Shop.Orders" end)
    end

    test "an earlier layer naming a later one is a layer finding" do
      config = [layers: [core: ["lib/shop/"], edge: ["lib/web/"]], contexts: @contexts]

      assert [{"layer", "Shop.Orders -> Shop.Web (1): a core context names a edge context"}] =
               [{Shop.Orders, Shop.Web, 1}, {Shop.Web, Shop.Orders, 1}]
               |> messages(config)
               |> Enum.filter(&(elem(&1, 0) == "layer"))
    end

    test "a module another context does not export is an export finding unless public" do
      edges = [
        {Shop.Orders, Shop.Basket.Line, 1},
        {Shop.Orders, Shop.Basket.Tax, 3},
        {Shop.Web, Shop.Basket.Cart, 1}
      ]

      found = messages(edges, contexts: @contexts, public: [Shop.Basket.Cart])

      assert {"export", "Shop.Orders -> Shop.Basket.Tax (3): not an export of Shop.Basket"} in found
      assert Enum.count(found, &(elem(&1, 0) == "export")) == 1
    end

    test "an export no other context names is an unused export" do
      found = messages([{Shop.Web, Shop.Orders, 1}], contexts: @contexts)
      unused = for {"unused export", m} <- found, do: m

      assert unused == [
               "Shop.Basket: an export no other context names",
               "Shop.Basket.Line: an export no other context names"
             ]
    end

    test "a context edge over or missing from the baseline is a baseline finding" do
      config = [
        contexts: @contexts,
        baseline: [{Shop.Web, Shop.Orders, 2}, {Shop.Web, Shop.Basket, 5}]
      ]

      edges = [
        {Shop.Web, Shop.Orders, 3},
        {Shop.Web, Shop.Basket, 1},
        {Shop.Basket, Shop.Orders, 1}
      ]

      assert for({"baseline", m} <- messages(edges, config), do: m) == [
               "Shop.Basket to Shop.Orders carries 1, the baseline 0",
               "Shop.Web to Shop.Orders carries 3, the baseline 2"
             ]

      assert for({"baseline", _} <- messages(edges, contexts: @contexts), do: 1) == []
    end

    @tag subject: "testing/FR-303/S3/a-ceiling-for-a-missing-path-fails"
    test "a baseline edge carrying none and a ceiling row for no context are stale" do
      config = [
        contexts: @contexts,
        baseline: [{Shop.Web, Shop.Basket, 2}],
        ceilings: %{"Shop.Gone" => 1}
      ]

      assert for({"stale", m} <- messages([], config), do: m) == [
               "Shop.Web to Shop.Basket carries none; `--write-baseline` drops the row",
               "Shop.Gone: a ceiling row for no context"
             ]
    end

    test "an export a source already exports is a listed export" do
      config = [contexts: @contexts, exports: %{Shop.Basket => [Shop.Basket.Line]}]

      assert {"listed export", "Shop.Basket.Line: listed, though Shop.Basket exports it already"} in messages(
               [],
               config
             )
    end

    test "a context listing other than its ceiling is a ceiling finding" do
      ceilings = %{"Shop.Orders" => 1, "Shop.Basket" => 3}
      found = for {"ceiling", m} <- messages([], contexts: @contexts, ceilings: ceilings), do: m

      assert found == [
               "Shop.Basket: 2 exports, the ceiling 3",
               "Shop.Web: 0 exports, the ceiling none"
             ]
    end

    test "a framework module the surface lacks is a surface finding" do
      edges = [{"Orders", Kit.Mailer, 2}, {"Orders", Kit.Mailer.Smtp, 1}, {"Orders", Other.X, 1}]
      config = [contexts: %{"Orders" => []}, surface: MapSet.new([Kit.Mailer])]

      assert for({"surface", m} <- messages(edges, config), do: m) == [
               "Orders -> Kit.Mailer.Smtp (1): in no package's api.snapshot"
             ]
    end
  end

  describe "measure/2" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "counts references to other nodes off the AST", %{tmp_dir: dir} do
      Application.put_env(:gatehouse, :cache_dir, Path.join(dir, "cache"))

      a =
        put(dir, "a.ex", """
        defmodule Shop.Orders.Place do
          @moduledoc "Shop.Basket in a doc never counts"
          alias Shop.Basket.{Line, Tax}
          def run, do: {Shop.Basket.total(), :"Elixir.Shop.Web.Page", Shop.Orders.x()}
        end
        """)

      nodes = %{Orders: :orders, Basket: :basket, Web: :web}

      assert Graph.measure([{a, :orders}], namespace: Shop, nodes: nodes) ==
               %{{:orders, :basket} => 2, {:orders, :web} => 1}
    end
  end

  test "reverse/2 and without_ported/3 keep the upward references not yet ported" do
    rank = %{a: 1, b: 2}
    refs = [{:a, "x", :b}, {:b, "y", :a}, {:a, "z", :b}]

    assert Graph.reverse(refs, &rank[&1]) == [{:a, "x", :b}, {:a, "z", :b}]
    assert Graph.without_ported(refs, [{:a, "x", :b}], & &1) == [{:b, "y", :a}]
  end

  describe "Layers" do
    @layers [
      framework: ["lib/f/"],
      platform: ["lib/p/", "lib/x.ex"],
      product: %{shop: ["lib/s/"], blog: ["lib/b/"]}
    ]

    test "the longest prefix decides and a keyed layer gives its key" do
      assert Layers.owner("lib/p/a.ex", @layers) == {:platform, nil}
      assert Layers.owner("lib/x.ex", @layers) == {:platform, nil}
      assert Layers.owner("lib/s/a.ex", @layers) == {:product, :shop}
      assert Layers.layer("lib/z.ex", @layers) == :unassigned
    end

    test "kind/4 reads sideways from keys and the rest from the rules" do
      rules = [upward: [framework: [:platform]], private: [platform: [:framework]]]

      assert Layers.kind({:product, :shop}, {:product, :blog}, true, rules) == :sideways
      assert Layers.kind({:product, :shop}, {:product, :shop}, true, rules) == nil
      assert Layers.kind({:framework, nil}, {:platform, nil}, true, rules) == :upward
      assert Layers.kind({:platform, nil}, {:framework, nil}, false, rules) == :private
      assert Layers.kind({:platform, nil}, {:framework, nil}, true, rules) == nil
      assert Layers.kind({:platform, nil}, nil, false, rules) == nil
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "measure/3 counts lines per layer", %{tmp_dir: dir} do
      put(dir, "lib/f/a.ex", "1\n2\n")
      put(dir, "lib/z.ex", "1\n")

      assert Layers.measure(dir, ["lib/f/a.ex", "lib/z.ex"], @layers) ==
               %{framework: 2, platform: 0, product: 0, unassigned: 1}
    end
  end

  describe "Baseline" do
    test "reads, writes and compares rows" do
      text = Baseline.write("# edges\n", %{{"B", "A"} => 2, {"A", "B"} => 1})
      assert text == "# edges\nA\tB\t1\nB\tA\t2\n"
      rows = Baseline.read(text)

      assert Baseline.compare(rows, %{{"A", "B"} => 2, {"C", "A"} => 1}) ==
               {[{"A", "B", 1, 2}, {"C", "A", nil, 1}], [{"B", "A", 2, 0}]}

      assert Baseline.lowered(rows, %{{"A", "B"} => 3, {"B", "A"} => 1}) == %{
               {"A", "B"} => 1,
               {"B", "A"} => 1
             }
    end
  end

  describe "Contexts" do
    test "owner/3 takes the longest prefix, by module or segment name" do
      contexts = Contexts.normalize([{Shop.Basket, []}, {Shop.Basket.Line, []}])
      assert Contexts.owner(Shop.Basket.Line.Tax, contexts, nil) == Shop.Basket.Line
      assert Contexts.owner(Shop.Orders, contexts, nil) == nil

      assert Contexts.owner(Shop.Basket.X, Contexts.normalize([{"Basket", []}]), Shop) == "Basket"
    end

    test "module/2 reads the namespace's own name as the namespace" do
      assert Contexts.module("Shop", Shop) == Shop
      assert Contexts.module("Basket", Shop) == Shop.Basket
    end
  end

  describe "References" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "full_names/2 resolves aliases, multi-aliases and literal concat", %{tmp_dir: dir} do
      Application.put_env(:gatehouse, :cache_dir, Path.join(dir, "cache"))

      path =
        put(dir, "a.ex", """
        defmodule Shop.A do
          alias Shop.Basket
          alias Shop.{Orders, Web.Page}
          def x, do: {Basket.Line, Module.concat([Shop, Tax]), Module.concat([Shop, var()])}
        end
        """)

      names = path |> References.walk(Shop) |> References.full_names(Shop)

      for name <- [Shop.A, Shop.Basket, Shop.Orders, Shop.Web.Page, Shop.Basket.Line, Shop.Tax],
          do: assert(name in names)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "platform/FR-067/a-literal-module-concat-is-a-name"
    test "a dotted string in Module.concat names the module it spells", %{tmp_dir: dir} do
      path =
        put(dir, "a.ex", """
        defmodule Other.A do
          @one Module.concat(["Shop.One"])
          @two Module.concat(["Shop", "Two"])
          @three Module.concat(~w(Shop.Three Deep))
          @four Module.safe_concat(["Shop.Four"])
          @five Module.concat("Shop.Five", "Deep")
          @six Module.concat(Shop, "Six")
          @dynamic Module.concat(["Shop.Dynamic", var()])
          @elsewhere Module.concat(["Elsewhere.One"])
        end
        """)

      names = path |> References.walk(Shop) |> References.full_names(Shop)

      assert Enum.sort(names) ==
               Enum.sort([
                 Shop.One,
                 Shop.Two,
                 Shop.Three.Deep,
                 Shop.Four,
                 Shop.Five.Deep,
                 Shop.Six
               ])
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "defined/1 lists the modules a file defines", %{tmp_dir: dir} do
      path = put(dir, "a.ex", "defmodule Shop.A do\n defmodule B, do: nil\nend\n")
      assert Shop.A in References.defined(path)
    end
  end

  describe "Surface" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "the snapshot rows of each package that has one, by root namespace", %{tmp_dir: dir} do
      put(dir, "kit/api.snapshot", "module Kit.Mailer\n  def deliver/1\nmodule Mix.Tasks.Kit\n")
      put(dir, "kit/lib/kit/mailer.ex", "defmodule Kit.Mailer do\nend\n")
      File.mkdir_p!(Path.join(dir, "bare"))

      packages = Surface.packages([Path.join(dir, "bare"), Path.join(dir, "kit")])
      assert packages == [Path.join(dir, "kit")]

      modules = Surface.modules(packages)
      assert modules == MapSet.new([Kit.Mailer, Mix.Tasks.Kit])
      assert Surface.namespaces(modules) == [Kit]
      assert Surface.defined(packages) == MapSet.new([Kit.Mailer])
    end
  end

  describe "Tree" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "measure/4 counts context edges and the modules each file names", %{tmp_dir: dir} do
      put(dir, "lib/shop/orders/place.ex", """
      defmodule Shop.Orders.Place do
        def run, do: {Shop.Basket.Line.x(), Shop.Basket.total(), Kit.Mailer.go(), Kit.Registry}
      end
      """)

      put(dir, "lib/shop/basket/line.ex", "defmodule Shop.Basket.Line do\nend\n")
      put(dir, "lib/shop/basket.ex", "defmodule Shop.Basket do\nend\n")
      put(dir, "lib/shop/repo.ex", "defmodule Shop.Repo do\nend\n")
      put(dir, "web/page.ex", "defmodule ShopWeb.Page do\n def x, do: Shop.Repo.all()\nend\n")

      graph = [root: "lib/shop", namespace: Shop, callers: ["web"]]
      edges = Tree.measure(dir, graph, [Kit], MapSet.new([Kit.Mailer]))

      assert {"Orders", "Basket", 2} in edges
      assert {"Orders", Shop.Basket.Line, 1} in edges
      assert {"Orders", Kit.Mailer, 1} in edges
      assert {"web", Shop.Repo, 1} in edges
      refute Enum.any?(edges, &(elem(&1, 1) == Kit.Registry))
      refute Enum.any?(edges, &(elem(&1, 0) == "Basket" and elem(&1, 1) == Shop.Basket))
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a missing root raises", %{tmp_dir: dir} do
      assert_raise RuntimeError, ~r/no lib\/shop/, fn ->
        Tree.measure(dir, [root: "lib/shop", namespace: Shop], [], MapSet.new())
      end
    end
  end

  describe "Migrations" do
    test "sql_tables/1 names DDL tables, row changes and database-wide statements" do
      tables = Migrations.sql_tables("ALTER TABLE orders ADD COLUMN x int; DELETE FROM baskets")
      assert "orders" in tables
      assert {:dml, "baskets"} in tables
    end

    test "parse/1 reads a migration's definitions" do
      parsed =
        Migrations.parse("""
        defmodule Shop.Repo.Migrations.Add do
          use Ecto.Migration
          def up, do: execute("CREATE TABLE t (id int)")
        end
        """)

      assert [%{name: :up}] = parsed.defs
    end
  end
end
