defmodule Ops.Gates.IncubatingLayersTest do
  # guards: platform/FR-255 - Ops.Layers.violations reads the `incubating:` key end to end
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "platform/FR-255/S1"
  test "an incubating file naming a product module is reported, the product naming it is not",
       %{tmp_dir: dir} do
    files = %{
      "apps/shop/lib/orders.ex" =>
        "defmodule Lagrange.Orders do\n  @moduledoc \"Text.\"\n  @moduledoc tier: :public\n  def a, do: Lagrange.Docs.a()\nend\n",
      "packages/shop_docs/mix.exs" => "",
      "packages/shop_docs/test/.keep" => "",
      "packages/shop_docs/lib/docs.ex" =>
        "defmodule Lagrange.Docs do\n  @moduledoc \"Text.\"\n  @moduledoc tier: :public\n  def a, do: Lagrange.Orders.a()\nend\n"
    }

    for {rel, body} <- files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    declaration = %{
      layers: [product: %{shop: ["apps/shop/lib/", "packages/shop_docs/"]}],
      incubating: %{"packages/shop_docs" => :shop}
    }

    assert [{:incubating, "packages/shop_docs/lib/docs.ex", Lagrange.Orders}] =
             Ops.Layers.violations(dir, declaration, [])
  end
end
