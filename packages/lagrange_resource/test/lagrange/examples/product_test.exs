defmodule Lagrange.Examples.ProductTest do
  @moduledoc "`verification/FR-1233`: derived examples build the product's own tenants and actors."
  use ExUnit.Case, async: true

  alias Lagrange.Examples.{Domain, Given, Product}
  alias Lagrange.Resource.Test.Shop

  use Lagrange.Examples.Domain,
    domain: Lagrange.Resource.Test.Shop,
    resources: [Lagrange.Resource.Test.Shop.Note],
    product: Lagrange.Resource.Test.Shop.Product

  @create Module.concat([__MODULE__, "LagrangeResourceTestShopNote", "Create"])

  @tag subject: "verification/FR-1233/S1"
  test "a product's own member runs the base, and another tenant's create is refused" do
    assert @create in __lagrange_suites__()
    assert @create.__lagrange_product__() == Shop.Product

    built = Given.build(@create, :generated)
    assert %Shop.User{role: :clerk} = built.actor
    assert built.actor.company_id == built.tenant.id

    names = Enum.map(@create.__lagrange_examples__().examples, & &1.name)
    assert :another_tenant in names
    assert :ok = Domain.run(@create, :generated, %{})
    assert :ok = Domain.run(@create, :another_tenant, %{})
  end

  @tag subject: "verification/FR-1233/S2"
  test "with no product module the platform's accounts are used" do
    assert Product.impl() == Product.Platform
    assert Product.impl(__MODULE__) == Product.Platform
    assert Product.Platform.member() == :member
  end

  @tag subject: "verification/FR-1233/S3"
  test "an actor kind the product cannot build fails naming the kind and the callback" do
    error =
      assert_raise ArgumentError, fn -> Given.base(:auditor, Shop.Product) end

    assert error.message =~ "Lagrange.Resource.Test.Shop.Product.actor/2"
    assert error.message =~ ":auditor"
  end
end
