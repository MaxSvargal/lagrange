defmodule Lagrange.Product.DeclarationTest do
  use ExUnit.Case, async: true

  alias Lagrange.Product.{Declaration, Info}

  defmodule HomeSet do
    use Lagrange.Product

    identity do
      name("Home set")
      currency(:usd)
      home("/projects")
    end
  end

  defmodule HomeOmitted do
    use Lagrange.Product

    identity do
      name("Home omitted")
      currency(:usd)
    end
  end

  @tag subject: "Lagrange.Product.Declaration/cached-declaration-configured-product-s"
  test "the cached declaration is the configured product's" do
    product = Application.fetch_env!(:lagrange_platform, :product)
    declaration = Declaration.get()

    assert declaration.product == product
    assert Declaration.identity() == Info.identity(product)
    assert Declaration.subject_names() == Info.subject_names(product)
    assert Declaration.kinds() == Enum.map(Info.kinds(product), & &1.name)
    assert Declaration.meters() == Info.meters(product)

    assert Declaration.sources() ==
             Map.new(Info.sources(product), &{Atom.to_string(&1.name), [module: &1.verifier]})
  end

  @tag subject: "Lagrange.Product.Declaration/platform-services-read-product-through"
  test "platform services read the product through the cache" do
    assert Lagrange.Accounts.GuidancePreference.kinds() == Declaration.kinds()
    assert Lagrange.Metering.meters() == Declaration.meters()
  end

  @tag subject: "Lagrange.Product.Info/identity-home-declared-or-root"
  test "the home is the declared one, or the root when none is declared" do
    assert Info.identity(HomeSet).home == "/projects"
    assert Info.identity(HomeOmitted).home == "/"
  end
end
