defmodule Axonn.Product.DeclarationTest do
  use ExUnit.Case, async: true

  alias Axonn.Product.{Declaration, Info}

  defmodule HomeSet do
    use Axonn.Product

    identity do
      name("Home set")
      currency(:usd)
      home("/projects")
    end
  end

  defmodule HomeOmitted do
    use Axonn.Product

    identity do
      name("Home omitted")
      currency(:usd)
    end
  end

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

  @tag subject: "Axonn.Product.Info/identity-home-declared-or-root"
  test "the home is the declared one, or the root when none is declared" do
    assert Info.identity(HomeSet).home == "/projects"
    assert Info.identity(HomeOmitted).home == "/"
  end
end
