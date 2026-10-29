defmodule Lagrange.Tenancy.HouseNameTest do
  @moduledoc """
  The house tenant's name (`tenancy/FR-009`, `Changes.HouseName`). A customer
  organization named after the product must not stop the first operator being created.
  """
  # Sync: house_tenant -- the house tenant is one row per database.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Platform.TestSupport.Generators

  defp product, do: Lagrange.Platform.Config.product_name()

  defp email, do: "operator-#{System.unique_integer([:positive])}@example.test"

  @tag subject: "Lagrange.Operators/house-named-axonn-name-free"
  test "the house is named after the product when the name is free" do
    assert Lagrange.Tenancy.provision_house_tenant!(authorize?: false).name == product()
  end

  @tag subject: "Lagrange.Operators/organization-named-axonn-leaves-house"
  test "an organization named after the product leaves the house the product's house, and operators are created" do
    customer = Generators.Tenancy.generate(Generators.Tenancy.tenant(name: product()))

    assert {:ok, first} = Lagrange.Operators.create_operator(email(), authorize?: false)
    assert {:ok, second} = Lagrange.Operators.create_operator(email(), authorize?: false)

    house = Ash.get!(Lagrange.Tenancy.Tenant, first.house_tenant_id, authorize?: false)
    assert house.name == product() <> " house"
    assert house.house?
    assert house.id != customer.id
    assert second.house_tenant_id == house.id
  end
end
