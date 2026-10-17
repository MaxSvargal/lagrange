defmodule Axonn.Product.DeclarationTest do
  use ExUnit.Case, async: true

  alias Axonn.Product.{Declaration, Info}

  @tag subject: "Axonn.Product.Declaration/cached-declaration-configured-product-s"
  test "the cached declaration is the configured product's" do
    product = Application.fetch_env!(:axonn, :product)
    declaration = Declaration.get()

    assert declaration.product == product
    assert Declaration.identity() == Info.identity(product)
    assert Declaration.subject_names() == Info.subject_names(product)
    assert Declaration.kinds() == Enum.map(Info.kinds(product), & &1.name)
    assert Declaration.meters() == Info.meters(product)

    assert Declaration.sources() ==
             Map.new(Info.sources(product), &{Atom.to_string(&1.name), [module: &1.verifier]})
  end

  @tag subject: "Axonn.Product.Declaration/platform-services-read-product-through"
  test "platform services read the product through the cache" do
    assert Axonn.Accounts.GuidancePreference.kinds() == Declaration.kinds()
    assert Axonn.Metering.meters() == Declaration.meters()
    assert Axonn.Webhooks.Inbound.source("stripe") == Axonn.Billing.Providers.Stripe
  end
end
