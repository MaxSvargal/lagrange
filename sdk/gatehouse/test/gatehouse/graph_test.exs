defmodule Gatehouse.GraphTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Graph
  alias Gatehouse.Graph.{Baseline, Contexts, Layers, Migrations, References}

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
  end

  describe "measure/2" do
    @tag :tmp_dir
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

    @tag :tmp_dir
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
  end

  describe "References" do
    @tag :tmp_dir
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

    @tag :tmp_dir
    test "defined/1 lists the modules a file defines", %{tmp_dir: dir} do
      path = put(dir, "a.ex", "defmodule Shop.A do\n defmodule B, do: nil\nend\n")
      assert Shop.A in References.defined(path)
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
