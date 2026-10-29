defmodule Gatehouse.CodemapTest do
  @moduledoc "`mix gatehouse.codemap`: the codemap's table, generated from declarations."
  use ExUnit.Case, async: true

  alias Gatehouse.Codemap

  setup do
    root = Gatehouse.Fixture.write!("brief_project", "codemap")
    on_exit(fn -> File.rm_rf!(root) end)

    files = %{
      ".gatehouse.exs" => """
      [
        graph: [namespace: Shop, contexts: "contexts.exs"],
        brief: [trees: [{"apps/shop", "apps/shop/lib/shop"}], tests: "test/shop"],
        codemap: [doc: "docs/codemap.md", packages: "packages/*", layers: "layers.exs"]
      ]
      """,
      "layers.exs" => ~s(%{layers: [library: ["packages/kit/"]]}),
      "packages/kit/mix.exs" => """
      defmodule Kit.MixProject do
        use Mix.Project
        def project, do: [app: :kit, description: "A kit for shops: " <> "carts and prices. Also more."]
      end
      """,
      "apps/shop/lib/shop.ex" => ~s(defmodule Shop do\n  @moduledoc "The shop. Its root."\nend\n),
      "apps/shop/lib/shop/orders.ex" => """
      defmodule Shop.Orders do
        @moduledoc \"\"\"
        Orders placed by a customer
        and priced (`orders/FR-001`). The rest is detail.

        A second paragraph.
        \"\"\"
      end
      """,
      "docs/codemap.md" =>
        "# Codemap\n\nProse.\n\n<!-- codemap:start -->\n<!-- codemap:end -->\n\nMore prose.\n"
    }

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), text)
    end

    %{root: root, doc: Path.join(root, "docs/codemap.md")}
  end

  defp add_context(root, name, file, doc) do
    contexts = Path.join(root, "contexts.exs")
    text = File.read!(contexts)

    File.write!(
      contexts,
      String.replace(text, "%{\n", "%{\n  #{inspect(name)} => [layer: :l1, rank: 3],\n")
    )

    File.write!(Path.join(root, file), "defmodule X do\n  @moduledoc #{inspect(doc)}\nend\n")
  end

  @tag scenario: "testing/FR-301/S1"
  test "testing/FR-301/S1 a new context appears in the map with path, layer and first moduledoc sentence",
       %{root: root, doc: doc} do
    add_context(
      root,
      "Billing",
      "apps/shop/lib/shop/billing.ex",
      "Charges an order. Then refunds."
    )

    Codemap.main(["--write"], root)
    text = File.read!(doc)

    assert text =~ "| `Billing` | `apps/shop/lib/shop/billing.ex` | l1 | Charges an order. |\n"

    assert text =~
             "| `Orders` | `apps/shop/lib/shop/orders` | l1 | Orders placed by a customer and priced (`orders/FR-001`). |\n"

    assert text =~ "| `Shop` | `apps/shop/lib/shop` | l3 | The shop. |\n"
    assert text =~ "| `Storefront` |  | l3 |  |\n"
    assert text =~ "| `kit` | `packages/kit` | library | A kit for shops: carts and prices. |\n"
    assert String.starts_with?(text, "# Codemap\n\nProse.\n\n<!-- codemap:start -->\n| Package |")
    assert String.ends_with?(text, "<!-- codemap:end -->\n\nMore prose.\n")
    assert Codemap.main([], root) == :ok
  end

  @tag scenario: "testing/FR-301/S2"
  test "testing/FR-301/S2 a context renamed without --write is reported as a stale row",
       %{root: root} do
    Codemap.main(["--write"], root)
    contexts = Path.join(root, "contexts.exs")
    File.write!(contexts, String.replace(File.read!(contexts), ~s("Catalog"), ~s("Products")))

    error = assert_raise Mix.Error, fn -> Codemap.main([], root) end
    assert error.message =~ "stale row: | `Catalog` | `apps/shop/lib/shop/catalog` | l1 |"
    assert error.message =~ "missing row: | `Products` |"
    assert error.message =~ "Fix: run `mix gatehouse.codemap --write`"
  end

  @tag subject: "Gatehouse.Codemap.rows/1/context-module-inside-its-directory"
  test "a context module kept at <dir>/<dir>.ex fills the row, after <dir>.ex",
       %{root: root} do
    for {file, doc} <- [
          {"apps/shop/lib/shop/catalog/catalog.ex", "Lists products. Then prices them."},
          {"apps/shop/lib/shop/orders/orders.ex", "Not the context module."}
        ] do
      File.write!(Path.join(root, file), "defmodule X do\n  @moduledoc #{inspect(doc)}\nend\n")
    end

    contexts = Map.new(Codemap.rows(root).contexts, &{&1.name, &1})

    assert %{path: "apps/shop/lib/shop/catalog", text: "Lists products."} = contexts["Catalog"]

    assert contexts["Orders"].text =~ "Orders placed by a customer and priced"
  end

  @tag subject: "Gatehouse.Codemap.check/3/no-region-names-markers"
  test "a doc with no region is told the markers", %{root: root, doc: doc} do
    File.write!(doc, "# Codemap\n")
    error = assert_raise Mix.Error, fn -> Codemap.main([], root) end

    assert error.message =~
             "docs/codemap.md has no <!-- codemap:start --> ... <!-- codemap:end --> region"
  end

  @tag subject: "Gatehouse.Codemap.rows/1/no-brief-section-packages-only"
  test "a project with no brief section maps its packages alone", %{root: root} do
    File.write!(
      Path.join(root, ".gatehouse.exs"),
      ~s([codemap: [doc: "docs/codemap.md", packages: "packages/*"]])
    )

    assert %{contexts: [], packages: [%{name: "kit", layer: ""}]} = Codemap.rows(root)
  end
end
