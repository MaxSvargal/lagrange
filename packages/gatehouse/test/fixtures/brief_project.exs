%{
  ".gatehouse.exs" => """
  [
    gates: Gatehouse.BriefTest.Gate,
    graph: [namespace: Shop, contexts: "contexts.exs"],
    brief: [trees: [{"apps/shop", "apps/shop/lib/shop"}], tests: "test/shop"]
  ]
  """,
  "contexts.exs" => """
  %{
    "Shop" => [layer: :l3],
    "Catalog" => [layer: :l1, rank: 1, exports: [Shop.Catalog.Price]],
    "Orders" => [layer: :l1, rank: 2, exports: [Shop.Orders.Pricing]],
    "Storefront" => [layer: :l3, exports: []]
  }
  """,
  "apps/shop/lib/shop.ex" => "defmodule Shop do\nend\n",
  "apps/shop/lib/shop/mailer.ex" => "defmodule Shop.Mailer do\nend\n",
  "apps/shop/lib/shop/orders.ex" => "defmodule Shop.Orders do\nend\n",
  "apps/shop/lib/shop/orders/pricing.ex" => "defmodule Shop.Orders.Pricing do\nend\n",
  "apps/shop/lib/shop/catalog/price.ex" => "defmodule Shop.Catalog.Price do\nend\n",
  "apps/shop/test/shop/orders/pricing_test.exs" => "",
  "apps/shop/test/shop/orders_test.exs" => "",
  "openspec/specs/fixture-orders/spec.md" => """
  ### Requirement: `fixture-orders/FR-001` — an order is priced

  `Shop.Orders.Pricing` prices it.

  ### Requirement: `fixture-orders/FR-002` — the catalog lists prices

  `Shop.Catalog.Price` is not an order's.
  """
}
